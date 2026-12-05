local M = {}

local config = require("go_tools.coverage.config")
local parser = require("go_tools.coverage.parser")
local history = require("go_tools.coverage.history")
local highlight = require("go_tools.coverage.highlight")
highlight.setup()

local state = {
	projects = {},
	running = {},
	restored = {},
}

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Go Coverage",
	})
end

local function get_root()
	local file = vim.api.nvim_buf_get_name(0)

	local path = file ~= ""
		and file
		or vim.fn.getcwd()

	local root = vim.fs.root(path, "go.mod")

	if not root then
		return nil
	end

	return vim.uv.fs_realpath(root) or root
end

function M.get_root()
	return get_root()
end

local function get_directory(root)
	local name = vim.fs.basename(root)
	local hash = vim.fn.sha256(root):sub(1, 12)

	local directory = vim.fs.joinpath(
		vim.fn.stdpath("data"),
		"coverage",
		name .. "-" .. hash
	)

	vim.fn.mkdir(directory, "p")

	return directory
end

local function show_summary(result)
	local stats = result.stats

	notify(string.format(
		"Coverage: %.2f%%\n"
		.. "Statements: %d\n"
		.. "Covered: %d\n"
		.. "Uncovered: %d\n"
		.. "Packages: %d\n"
		.. "Files: %d",
		stats.percent,
		stats.statements,
		stats.covered,
		stats.uncovered,
		vim.tbl_count(result.packages),
		vim.tbl_count(result.files)
	))
end

function M.get_result(root)
	root = root or get_root()

	if not root then
		return nil
	end

	return state.projects[root]
end

local function get_module(root)
	local path = vim.fs.joinpath(root, "go.mod")

	if vim.fn.filereadable(path) ~= 1 then
		return nil
	end

	for _, line in ipairs(vim.fn.readfile(path)) do
		local module = line:match(
			"^%s*module%s+(%S+)"
		)

		if module then
			return module:gsub('"', "")
		end
	end

	return nil
end

function M.run(scope, callback)
	scope = scope or "project"

	if scope ~= "project" and scope ~= "package" then
		notify("Invalid coverage scope", vim.log.levels.ERROR)
		return
	end

	local root = get_root()

	if not root then
		notify("Go module not found", vim.log.levels.WARN)
		return
	end

	if state.running[root] then
		notify(
			"Coverage analysis is already running",
			vim.log.levels.WARN
		)
		return
	end

	local cwd = root
	local target = "./..."

	if scope == "package" then
		local file = vim.api.nvim_buf_get_name(0)

		if vim.bo.filetype ~= "go" or file == "" then
			notify(
				"Current file is not a Go file",
				vim.log.levels.WARN
			)
			return
		end

		cwd = vim.fs.dirname(file)
		target = "."
	end

	local directory = get_directory(root)

	local profile = vim.fs.joinpath(
		directory,
		vim.fs.basename(vim.fn.tempname()) .. ".out"
	)

	local runner = config.runner

	local valid_modes = {
		set = true,
		count = true,
		atomic = true,
	}

	if not valid_modes[runner.covermode] then
		notify(
			"Invalid coverage mode",
			vim.log.levels.ERROR
		)

		return
	end

	if runner.race and runner.covermode ~= "atomic" then
		notify(
			"Race detector requires atomic coverage mode",
			vim.log.levels.ERROR
		)

		return
	end

	local args = {
		"go",
		"test",
		"-count=1",
		"-covermode=" .. runner.covermode,
		"-coverprofile=" .. profile,
		"-timeout=" .. runner.timeout,
	}

	if runner.race then
		table.insert(args, "-race")
	end

	if runner.coverpkg then
		table.insert(args, "-coverpkg=./...")
	end

	if runner.build_tags ~= "" then
		table.insert(
			args,
			"-tags=" .. runner.build_tags
		)
	end

	vim.list_extend(args, runner.extra_args)

	table.insert(args, target)

	if runner.autosave then
		local ok, err = pcall(vim.cmd, "wall")

		if not ok then
			notify(
				"Cannot save files:\n" .. tostring(err),
				vim.log.levels.ERROR
			)

			return
		end
	end

	vim.cmd("wall")
	local started_at = os.time()
	local module = get_module(root)

	state.running[root] = true

	notify("Running coverage [" .. scope .. "]...")

	local started, err = pcall(vim.system, args, {
		cwd = cwd,
		text = true,
	}, function(process)
		vim.schedule(function()
			state.running[root] = nil

			if process.code ~= 0 then
				vim.fn.delete(profile)

				notify(
					"Tests failed:\n"
					.. (process.stdout or "")
					.. (process.stderr or ""),
					vim.log.levels.ERROR
				)

				return
			end

			local result, parse_error = parser.parse(profile)

			if not result then
				vim.fn.delete(profile)
				notify(parse_error, vim.log.levels.ERROR)
				return
			end

			result.root = root
			result.cwd = cwd
			result.scope = scope
			result.profile = profile
			result.created_at = os.time()
			result.module = module
			result.started_at = started_at

			result.hashes = history.collect_hashes(result)

			if config.history.auto_save then
				local report = require(
					"go_tools.coverage.statistics"
				).build(result)

				local entry, save_error = history.save(
					result,
					report
				)

				if entry then
					local temporary_profile = result.profile

					result.profile = entry.profile
					result.history_id = entry.id
					result.history_directory = entry.directory

					vim.fn.delete(temporary_profile)
				else
					notify(
						"Cannot save coverage history:\n"
						.. tostring(save_error),
						vim.log.levels.WARN
					)
				end
			end

			local previous = state.projects[root]

			state.projects[root] = result

			if previous
				and previous.profile
				and not previous.history_id then
				vim.fn.delete(previous.profile)
			end

			highlight.refresh()
			if callback then
				callback(result)
			else
				show_summary(result)
			end
		end)
	end)

	if not started then
		state.running[root] = nil

		notify(
			"Cannot start coverage:\n" .. tostring(err),
			vim.log.levels.ERROR
		)
	end
end

function M.run_project()
	M.run("project")
end

function M.run_package()
	M.run("package")
end

function M.summary()
	local report = M.get_statistics()

	if not report then
		notify(
			"No coverage results",
			vim.log.levels.WARN
		)
		return
	end

	require("go_tools.coverage.view").open(report)
end

function M.toggle()
	highlight.toggle()
end

function M.select_mode()
	highlight.select_mode()
end

function M.clear()
	local root = get_root()

	if not root then
		return
	end

	local result = state.projects[root]

	if result
		and result.profile
		and not result.history_id then
		vim.fn.delete(result.profile)
	end

	state.projects[root] = nil

	highlight.refresh()

	notify("Coverage cleared")
end

function M.get_statistics(root)
	local result = M.get_result(root)

	if not result then
		return nil
	end

	return require("go_tools.coverage.statistics").build(result)
end

function M.get_history(root)
	root = root or get_root()

	if not root then
		return {}
	end

	return history.list(root)
end

function M.restore_latest()
	local root = get_root()

	if not root then
		return
	end

	local entry = history.latest(
		root,
		"project"
	)

	if not entry then
		notify(
			"No coverage history",
			vim.log.levels.WARN
		)

		return
	end

	local result, err = history.load(entry)

	if not result then
		notify(
			err,
			vim.log.levels.ERROR
		)

		return
	end

	state.projects[root] = result

	highlight.refresh()

	show_summary(result)
end

function M.load_history_report(entry)
	local report, err = history.load_statistics(
		entry
	)

	if not report then
		notify(err, vim.log.levels.ERROR)
		return
	end

	local result, load_error = history.load(entry)

	if not result then
		notify(
			load_error,
			vim.log.levels.ERROR
		)
		return
	end

	report.history_id = entry.id
	report.history_name = entry.name
	report.hashes = entry.hashes
	report.module = entry.module
	report.cwd = entry.cwd

	report.counts.stale_files = 0
	report.counts.unavailable_files = 0

	for _, package in ipairs(report.packages) do
		for _, file in ipairs(package.files) do
			file.error = nil

			file.stale = not history.is_fresh(
				result,
				file.profile_path
			)

			if not file.path
				or vim.fn.filereadable(
					file.path
				) ~= 1 then
				file.error = "Source unavailable"

				report.counts.unavailable_files =
					report.counts.unavailable_files + 1
			elseif file.stale then
				report.counts.stale_files =
					report.counts.stale_files + 1
			end

			for _, fn in ipairs(file.functions) do
				fn.stale = file.stale
				fn.error = file.error
				fn.profile_path = file.profile_path
			end
		end
	end

	return report
end

function M.open_history_entry(entry)
	local report = M.load_history_report(entry)

	if report then
		return require("go_tools.coverage.view").open(report)
	end
end

function M.open_history()
	local root = get_root()

	if not root then
		notify(
			"Go module not found",
			vim.log.levels.WARN
		)
		return
	end

	return require("go_tools.coverage.view").open_history(root)
end

function M.activate_history_entry(entry)
	local result, err = history.load(entry)

	if not result then
		notify(
			err,
			vim.log.levels.ERROR
		)

		return false
	end

	local previous = state.projects[result.root]

	if previous
		and previous.profile
		and not previous.history_id then
		vim.fn.delete(previous.profile)
	end

	state.projects[result.root] = result

	highlight.refresh()

	notify(string.format(
		"Coverage activated: %.2f%%",
		result.stats.percent
	))

	return true
end

function M.delete_history_entry(entry)
	local ok, err = history.delete(entry)

	if not ok then
		notify(
			err,
			vim.log.levels.ERROR
		)

		return false
	end

	local active = state.projects[entry.root]

	if active
		and active.history_id == entry.id then
		state.projects[entry.root] = nil

		highlight.refresh()
	end

	notify("Coverage snapshot deleted")

	return true
end

function M.clear_history(root)
	root = root or get_root()

	if not root then
		return
	end

	local deleted, failed = history.delete_all(
		root
	)

	local active = state.projects[root]

	if active
		and active.history_id
		and vim.fn.filereadable(
			active.profile
		) ~= 1 then
		state.projects[root] = nil

		highlight.refresh()
	end

	notify(string.format(
			"Deleted snapshots: %d\nFailed: %d",
			deleted,
			failed
		), failed > 0
		and vim.log.levels.WARN
		or vim.log.levels.INFO
	)
end

function M.save_snapshot()
	local result = M.get_result()

	if not result then
		notify(
			"No coverage results",
			vim.log.levels.WARN
		)

		return
	end

	vim.ui.input({
		prompt = "Snapshot name: ",
	}, function(name)
		if not name or name == "" then
			return
		end

		local report

		if result.history_directory then
			report = history.load_statistics({
				directory = result.history_directory,
			})
		else
			report = require(
				"coverage.statistics"
			).build(result)
		end

		if not report then
			notify(
				"Cannot load snapshot statistics",
				vim.log.levels.ERROR
			)
			return
		end

		local entry, err = history.save(
			result,
			report,
			name
		)

		if not entry then
			notify(
				err,
				vim.log.levels.ERROR
			)

			return
		end

		notify(
			"Coverage snapshot saved: " .. name
		)
	end)
end

function M.select_comparison(callback, root)
	local entries = root
		and history.list(root)
		or M.get_history()

	if #entries < 2 then
		notify(
			"At least two coverage snapshots are required",
			vim.log.levels.WARN
		)

		return
	end

	local comparison = require(
		"coverage.comparison"
	)

	local function format_entry(entry)
		local name = entry.name

		if not name or name == "" then
			name = os.date(
				"%d.%m.%Y %H:%M:%S",
				entry.created_at
			)
		end

		local scope = entry.scope or "project"

		if scope == "package" and entry.cwd then
			scope = scope .. ": "
				.. vim.fs.basename(entry.cwd)
		end

		local percent = entry.stats.statements > 0
			and string.format(
				"%.2f%%",
				entry.stats.percent
			)
			or "N/A"

		return string.format(
			"%s | %s | %s",
			name,
			percent,
			scope
		)
	end

	vim.ui.select(entries, {
		prompt = "Select baseline coverage",
		format_item = format_entry,
	}, function(baseline)
		if not baseline then
			return
		end

		local candidates = {}

		for _, entry in ipairs(entries) do
			if comparison.compatible(
					baseline,
					entry
				) then
				table.insert(
					candidates,
					entry
				)
			end
		end

		if #candidates == 0 then
			notify(
				"No compatible coverage snapshots",
				vim.log.levels.WARN
			)

			return
		end

		vim.ui.select(candidates, {
			prompt = "Select candidate coverage",
			format_item = format_entry,
		}, function(candidate)
			if not candidate then
				return
			end

			local result, err = comparison.build(
				baseline,
				candidate
			)

			if not result then
				notify(
					err,
					vim.log.levels.ERROR
				)

				return
			end

			callback(result)
		end)
	end)
end

function M.compare()
	M.select_comparison(function(result)
		require("go_tools.coverage.view").open_comparison(result)
	end)
end

function M.auto_restore(root)
	if not config.history.auto_restore then
		return false
	end

	root = root or get_root()

	if not root then
		return false
	end

	if state.restored[root] then
		return false
	end

	state.restored[root] = true

	if state.projects[root] or state.running[root] then
		return false
	end

	local entry = history.latest(
		root,
		"project"
	)

	if not entry then
		return false
	end

	local result, err = history.load(entry)

	if not result then
		notify(
			"Cannot restore coverage:\n"
			.. tostring(err),
			vim.log.levels.WARN
		)

		return false
	end

	state.projects[root] = result

	highlight.refresh()

	return true
end

config.subscribe(function(section, key)
	if section ~= nil
		and section ~= "history" then
		return
	end

	if section == "history"
		and key ~= "auto_restore" then
		return
	end

	if not config.history.auto_restore then
		return
	end

	local root = get_root()

	if not root then
		return
	end

	M.auto_restore(root)
end)

return M
