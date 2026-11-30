local M = {}

local base_directory = vim.fs.joinpath(
	vim.fn.stdpath("data"),
	"coverage"
)

local function normalize(path)
	return vim.uv.fs_realpath(path)
		or vim.fs.normalize(path)
end

local function get_directory(root)
	root = normalize(root)

	local name = vim.fs.basename(root)
	local hash = vim.fn.sha256(root):sub(1, 12)

	return vim.fs.joinpath(
		base_directory,
		name .. "-" .. hash
	)
end

local function write_json(path, data)
	local ok, encoded = pcall(
		vim.json.encode,
		data
	)

	if not ok then
		return nil, tostring(encoded)
	end

	local written, result = pcall(
		vim.fn.writefile,
		{ encoded },
		path
	)

	if not written or result ~= 0 then
		return nil, "Cannot write " .. path
	end

	return true
end

local function read_json(path)
	if vim.fn.filereadable(path) ~= 1 then
		return nil
	end

	local ok, result = pcall(function()
		local content = table.concat(
			vim.fn.readfile(path),
			"\n"
		)

		return vim.json.decode(content)
	end)

	if not ok then
		return nil
	end

	return result
end

local function resolve_file(result, path)
	if path:sub(1, 1) == "/" then
		return normalize(path)
	end

	if not result.module then
		return nil
	end

	local prefix = result.module .. "/"

	if path:sub(1, #prefix) ~= prefix then
		return nil
	end

	return normalize(
		vim.fs.joinpath(
			result.root,
			path:sub(#prefix + 1)
		)
	)
end

local function hash_file(path)
	local file = io.open(path, "rb")

	if not file then
		return nil
	end

	local content = file:read("*a")

	file:close()

	if not content then
		return nil
	end

	return vim.fn.sha256(content)
end

function M.collect_hashes(result)
	local hashes = {}

	for profile_path in pairs(result.files) do
		local path = resolve_file(
			result,
			profile_path
		)

		if path then
			local hash = hash_file(path)

			if hash then
				hashes[profile_path] = hash
			end
		end
	end

	return hashes
end

function M.is_fresh(result, profile_path)
	local hashes = result.hashes or {}

	local expected = hashes[profile_path]

	if not expected then
		return false
	end

	local path = resolve_file(
		result,
		profile_path
	)

	if not path then
		return false
	end

	local buf = vim.fn.bufnr(path)

	if buf ~= -1
		and vim.api.nvim_buf_is_loaded(buf)
		and vim.bo[buf].modified then
		return false
	end

	return hash_file(path) == expected
end

local function create_directory(root)
	local parent = get_directory(root)

	vim.fn.mkdir(parent, "p")

	local id = os.date("%Y%m%d-%H%M%S")
		.. "-"
		.. vim.fs.basename(vim.fn.tempname())

	local directory = vim.fs.joinpath(
		parent,
		id
	)

	vim.fn.mkdir(directory, "p")

	return directory, id
end

function M.save(result, report, name)
	if not result or not report then
		return nil, "No coverage results"
	end

	local directory, id = create_directory(
		result.root
	)

	local profile = vim.fs.joinpath(
		directory,
		"coverage.out"
	)

	local copied, copy_error = vim.uv.fs_copyfile(
		result.profile,
		profile
	)

	if not copied then
		vim.fn.delete(directory, "rf")

		return nil, copy_error
	end

	local metadata = {
		version = 1,

		id = id,
		name = name or "",

		root = result.root,
		cwd = result.cwd,
		module = result.module,

		scope = result.scope,
		mode = result.mode,

		started_at = result.started_at,
		created_at = result.created_at or os.time(),

		saved_at = os.time(),

		stats = result.stats,
		counts = report.counts,

		hashes = result.hashes
			or M.collect_hashes(result),
	}

	local ok, err = write_json(
		vim.fs.joinpath(
			directory,
			"metadata.json"
		),
		metadata
	)

	if not ok then
		vim.fn.delete(directory, "rf")
		return nil, err
	end

	ok, err = write_json(
		vim.fs.joinpath(
			directory,
			"statistics.json"
		),
		report
	)

	if not ok then
		vim.fn.delete(directory, "rf")
		return nil, err
	end

	metadata.directory = directory
	metadata.profile = profile

	return metadata
end

function M.list(root)
	local directory = get_directory(root)

	local entries = {}

	local scan = vim.uv.fs_scandir(directory)

	if not scan then
		return entries
	end

	while true do
		local name, kind = vim.uv.fs_scandir_next(
			scan
		)

		if not name then
			break
		end

		if kind == "directory" then
			local path = vim.fs.joinpath(
				directory,
				name
			)

			local metadata = read_json(
				vim.fs.joinpath(
					path,
					"metadata.json"
				)
			)

			local profile = vim.fs.joinpath(
				path,
				"coverage.out"
			)

			local statistics = vim.fs.joinpath(
				path,
				"statistics.json"
			)

			if metadata
				and metadata.version == 1
				and metadata.root == normalize(root)
				and vim.fn.filereadable(profile) == 1
				and vim.fn.filereadable(statistics) == 1 then
				metadata.directory = path
				metadata.profile = profile

				table.insert(entries, metadata)
			end
		end
	end

	table.sort(entries, function(a, b)
		if a.saved_at == b.saved_at then
			return a.id > b.id
		end

		return a.saved_at > b.saved_at
	end)

	return entries
end

function M.latest(root, scope, cwd)
	for _, entry in ipairs(M.list(root)) do
		if not scope or entry.scope == scope then
			if not cwd or entry.cwd == cwd then
				return entry
			end
		end
	end

	return nil
end

function M.load(entry)
	if not entry then
		return nil, "Coverage entry not found"
	end

	local parser = require("coverage.parser")

	local result, err = parser.parse(
		entry.profile
	)

	if not result then
		return nil, err
	end

	result.root = entry.root
	result.cwd = entry.cwd
	result.module = entry.module
	result.scope = entry.scope

	result.started_at = entry.started_at
	result.created_at = entry.created_at

	result.profile = entry.profile
	result.hashes = entry.hashes or {}

	result.history_id = entry.id
	result.history_directory = entry.directory

	return result
end

function M.load_statistics(entry)
	if not entry then
		return nil, "Coverage entry not found"
	end

	local report = read_json(
		vim.fs.joinpath(
			entry.directory,
			"statistics.json"
		)
	)

	if not report then
		return nil, "Cannot load coverage statistics"
	end

	return report
end

function M.rename(entry, name)
	if not entry then
		return nil, "Coverage entry not found"
	end

	local path = vim.fs.joinpath(
		entry.directory,
		"metadata.json"
	)

	local metadata = read_json(path)

	if not metadata then
		return nil, "Cannot read coverage metadata"
	end

	metadata.name = name or ""

	local ok, err = write_json(
		path,
		metadata
	)

	if not ok then
		return nil, err
	end

	entry.name = metadata.name

	return true
end

function M.delete(entry)
	if not entry then
		return nil, "Coverage entry not found"
	end

	local expected = vim.fs.joinpath(
		get_directory(entry.root),
		entry.id
	)

	if vim.fs.normalize(entry.directory)
		~= vim.fs.normalize(expected) then
		return nil, "Invalid coverage directory"
	end

	if vim.fn.delete(expected, "rf") ~= 0 then
		return nil, "Cannot delete coverage entry"
	end

	return true
end

function M.delete_all(root)
	local deleted = 0
	local failed = 0

	for _, entry in ipairs(M.list(root)) do
		if M.delete(entry) then
			deleted = deleted + 1
		else
			failed = failed + 1
		end
	end

	return deleted, failed
end

-- Pure report projections shared by screen specifications.
local function report_get_name(entry)
	if entry.name and entry.name ~= "" then
		return entry.name
	end

	return os.date(
		"%d.%m.%Y %H:%M:%S",
		entry.created_at
	)
end


local function report_matches_filter(entry, filter)
	if filter == "all" then
		return true
	elseif filter == "named" then
		return entry.name
			and entry.name ~= ""
	end

	return entry.scope == filter
end


local function report_scope_key(entry)
	if entry.scope == "package" then
		return "package:" .. (entry.cwd or "")
	end

	return entry.scope or "project"
end


local function report_calculate_deltas(entries)
	local deltas = {}
	local previous = {}

	for i = #entries, 1, -1 do
		local entry = entries[i]
		local key = report_scope_key(entry)
		local older = previous[key]

		if older
			and older.stats.statements > 0
			and entry.stats.statements > 0 then
			deltas[entry.id] =
				entry.stats.percent
				- older.stats.percent
		end

		previous[key] = entry
	end

	return deltas
end


local function report_get_entries(state)
	local entries = {}

	for _, entry in ipairs(state.entries) do
		if report_matches_filter(entry, state.filter) then
			table.insert(entries, entry)
		end
	end

	table.sort(entries, function(a, b)
		if state.sort == "oldest" then
			if a.saved_at ~= b.saved_at then
				return a.saved_at < b.saved_at
			end

			return a.id < b.id
		elseif state.sort == "highest" then
			if a.stats.percent ~= b.stats.percent then
				return a.stats.percent
					> b.stats.percent
			end
		elseif state.sort == "lowest" then
			if a.stats.percent ~= b.stats.percent then
				return a.stats.percent
					< b.stats.percent
			end
		elseif state.sort == "name" then
			if report_get_name(a) ~= report_get_name(b) then
				return report_get_name(a) < report_get_name(b)
			end
		end

		if a.saved_at ~= b.saved_at then
			return a.saved_at > b.saved_at
		end

		return a.id > b.id
	end)

	return entries
end


local function report_get_best(entries)
	local best

	for _, entry in ipairs(entries) do
		if entry.scope == "project"
			and entry.stats.statements > 0 then
			if not best
				or entry.stats.percent
				> best.stats.percent then
				best = entry
			end
		end
	end

	return best
end


local function report_get_latest(entries)
	for _, entry in ipairs(entries) do
		if entry.scope == "project" then
			return entry
		end
	end
end


M.snapshot_name = report_get_name
M.matches_filter = report_matches_filter
M.scope_key = report_scope_key
M.deltas = report_calculate_deltas
M.select_entries = report_get_entries
M.best = report_get_best
M.latest_snapshot = report_get_latest

return M
