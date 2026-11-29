local M = {}

local uv = vim.uv or vim.loop

local config = require("go_tools.duplicates.config")
local scanner = require("go_tools.duplicates.engine.scanner")
local cache_module = require("go_tools.duplicates.storage.cache")
local detector = require("go_tools.duplicates.engine.detector")
local similarity = require("go_tools.duplicates.engine.similarity")
local grouping = require("go_tools.duplicates.engine.grouping")
local statistics = require("go_tools.duplicates.engine.statistics")
local history = require("go_tools.duplicates.storage.history")

local initialized = false

local caches = {}
local results = {}
local running = {}

local progress_callback

function M.set_progress_callback(callback)
	progress_callback = callback
end

local function progress(stage)
	if progress_callback then
		progress_callback(stage)
	end
end

local function notify(message, level)
	vim.notify(
		tostring(message),
		level or vim.log.levels.INFO,
		{
			title = "Duplicate Detection",
		}
	)
end

function M.setup()
	if initialized then
		return true
	end

	local ok, err = config.load()

	if not ok then
		return nil, err
	end

	initialized = true

	return true
end

function M.find_root(path)
	if not path or path == "" then
		path = vim.api.nvim_buf_get_name(0)
	end

	if path == "" then
		path = uv.cwd()
	end

	return scanner.find_root(path)
end

local function get_cache(root)
	local enabled = config.get("storage", "cache")

	if not caches[root] then
		caches[root] = cache_module.new({
			enabled = enabled,
		})
	else
		caches[root].set_enabled(enabled)
	end

	return caches[root]
end

local function canonicalize(value)
	if type(value) ~= "table" then
		return value
	end

	if vim.islist(value) then
		local result = {}

		for index, item in ipairs(value) do
			result[index] = canonicalize(item)
		end

		return result
	end

	local keys = vim.tbl_keys(value)

	table.sort(keys)

	local result = {}

	for _, key in ipairs(keys) do
		table.insert(result, {
			key,
			canonicalize(value[key]),
		})
	end

	return result
end

local function project_hash(files, settings)
	local entries = {}

	for _, file in ipairs(files) do
		if not file.content_hash then
			return nil
		end

		table.insert(entries, {
			file.relative_path or file.path,
			file.content_hash,
		})
	end

	table.sort(entries, function(a, b)
		return a[1] < b[1]
	end)

	local data = {
		version = 1,

		files = entries,

		detection = settings.detection,
		normalization = settings.normalization,
		scope = settings.scope,
	}

	return vim.fn.sha256(
		vim.json.encode(
			canonicalize(data)
		)
	)
end

local function save_history(result)
	local storage = result.settings.storage

	if not storage.auto_history then
		return
	end

	if history.should_save(
			result.root,
			result.project_hash
		) then
		local snapshot, err = history.save(
			result.root,
			result,
			{
				timestamp = result.timestamp,
				settings = result.settings,
				git = result.git,
			}
		)

		if not snapshot then
			notify(
				"Cannot save history: "
				.. tostring(err),
				vim.log.levels.WARN
			)

			return
		end
	end

	local cleanup = history.cleanup(
		result.root,
		{
			max_snapshots = storage.max_snapshots,
			retention_days = storage.retention_days,
		}
	)

	if #cleanup.errors > 0 then
		notify(
			"Some snapshots could not be removed",
			vim.log.levels.WARN
		)
	end
end

local function analyze(root)
	local started = uv.hrtime()

	local settings = config.get()
	local detection = settings.detection

	-- 1. Scan project

	local scanned, scan_error = scanner.scan(
		root,
		config.scanner_options()
	)

	if not scanned then
		return nil, scan_error
	end

	-- 2. Tokenize files using incremental cache

	local cache = get_cache(root)

	local parsed = cache.scan(
		scanned.files,
		{
			ignore_comments = false,
		}
	)

	-- 3. Detect duplicates

	local input = {}

	if detection.exact then
		local exact = detector.detect(
			parsed.files,
			config.detector_options("exact")
		)

		vim.list_extend(
			input,
			exact.pairs
		)
	end

	if detection.structural then
		local structural = detector.detect(
			parsed.files,
			config.detector_options("structural")
		)

		for _, pair in ipairs(structural.pairs) do
			if pair.kind == "structural"
				or detection.exact then
				table.insert(input, pair)
			end
		end
	end

	if detection.similar then
		local similar = similarity.detect(
			parsed.files,
			config.similarity_options()
		)

		vim.list_extend(
			input,
			similar.pairs
		)
	end

	-- 4. Build duplicate groups

	local grouped = grouping.build(
		input,
		config.grouping_options()
	)

	-- 5. Calculate statistics

	local stats = statistics.build(
		parsed.files,
		grouped.groups,
		config.statistics_options()
	)

	-- Files that could not be read or tokenized.
	-- Invalid syntax is already handled by statistics.

	stats.skipped_files = stats.skipped_files
		+ #parsed.errors

	-- 6. Build analysis result
	local hash

	if #parsed.errors == 0
		and #scanned.errors == 0 then
		hash = project_hash(
			parsed.files,
			settings
		)
	end

	local result = {
		root = root,
		timestamp = os.time(),

		project_hash = hash,

		settings = settings,

		groups = grouped.groups,
		pairs = grouped.pairs,

		statistics = stats,

		git = history.git(root),

		cache = {
			cached = parsed.cached,
			parsed = parsed.parsed,
			invalid = parsed.invalid,

			statistics = cache.stats(),
		},

		scan = {
			files = #scanned.files,
			skipped = scanned.skipped,
			errors = scanned.errors,
		},

		errors = {
			scanner = scanned.errors,
			parser = parsed.errors,
		},

		duration_ms = (
			uv.hrtime() - started
		) / 1000000,
	}

	return result
end

function M.analyze(root)
	local initialized_ok, setup_error = M.setup()

	if not initialized_ok then
		return nil, setup_error
	end

	local resolved, root_error = M.find_root(root)

	if not resolved then
		return nil, root_error
			or "Go project not found"
	end

	root = resolved

	if running[root] then
		return nil, "Analysis is already running"
	end

	running[root] = true

	progress("Saving history")

	local ok, result, err = pcall(
		analyze,
		root
	)

	running[root] = nil

	if not ok then
		return nil, result
	end

	if not result then
		return nil, err
	end

	results[root] = result

	local saved, history_error = pcall(
		save_history,
		result
	)

	if not saved then
		notify(
			history_error,
			vim.log.levels.WARN
		)
	end

	return result
end

function M.get_result(root)
	root = M.find_root(root)

	if not root then
		return nil
	end

	return results[root]
end

function M.clear_cache(root)
	root = M.find_root(root)

	if not root then
		return false
	end

	if caches[root] then
		caches[root].clear()
	end

	return true
end

function M.is_running(root)
	root = M.find_root(root)

	if not root then
		return false
	end

	return running[root] == true
end

return M
