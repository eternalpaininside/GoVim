local M = {}

local interfaces = require("go_tools.mockgen.interfaces")
local generator = require("go_tools.mockgen.generator")
local planner = require("go_tools.mockgen.planner")
local runner = require("go_tools.mockgen.runner")
local config = require("go_tools.mockgen.config")

local quick_execution = nil

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Mock Generator",
	})
end

local function open_file(path, source_win)
	if source_win
		and vim.api.nvim_win_is_valid(source_win) then
		vim.api.nvim_set_current_win(source_win)
	end

	vim.cmd.edit(vim.fn.fnameescape(path))
end

local function execute(options, close, source_win)
	local valid, err = generator.validate(options)

	if not valid then
		notify(err, vim.log.levels.WARN)
		return
	end

	local function start()
		close()

		notify("Generating mocks...")

		generator.generate(options, function(path, error_message)
			if not path then
				notify(
					error_message,
					vim.log.levels.ERROR
				)

				return
			end

			notify(
				"Mock generated:\n"
				.. vim.fn.fnamemodify(path, ":~")
			)

			if options.auto_open then
				open_file(path, source_win)
			end
		end)
	end

	local destination =
		generator.resolve_destination(options)

	if options.overwrite
		and vim.uv.fs_lstat(destination) then
		vim.ui.select({
			"Cancel",
			"Overwrite",
		}, {
			prompt = "Overwrite existing mock?",
		}, function(choice)
			if choice == "Overwrite" then
				start()
			end
		end)
	else
		start()
	end
end

local function open_options(options, source_win)
	return M.open()
end

local function open_entries(entries, source_win)
	if #entries == 0 then
		return
	end

	local first = entries[1]

	for _, entry in ipairs(entries) do
		if entry.directory ~= first.directory
			or entry.package ~= first.package then
			notify(
				"Select interfaces from one Go package",
				vim.log.levels.WARN
			)

			return
		end
	end

	local options = generator.create_options(entries)

	open_options(options, source_win)
end


function M.quick_generate()
	if quick_execution
		and quick_execution:is_running() then
		notify(
			"Mock generation is already running",
			vim.log.levels.WARN
		)

		return
	end

	local entry = interfaces.under_cursor()

	if not entry then
		notify(
			"No Go interface under cursor",
			vim.log.levels.WARN
		)

		return
	end

	local defaults = config.get()

	local settings = vim.tbl_extend(
		"force",
		planner.defaults(),
		{
			directory = defaults.directory,
			prefix = defaults.prefix,
			autosave = defaults.autosave,
			auto_format = defaults.auto_format,
			build_flags = defaults.build_flags,
			extra_args = defaults.extra_args,

			overwrite = false,
		}
	)

	local tasks, err = planner.create(
		{ entry },
		settings
	)

	if not tasks then
		notify(
			err or "Failed to create generation plan",
			vim.log.levels.ERROR
		)

		return
	end

	local task = tasks[1]

	local destination =
		generator.resolve_destination(task.options)

	if vim.uv.fs_lstat(destination) then
		notify(
			"Mock already exists:\n"
			.. vim.fn.fnamemodify(destination, ":~")
			.. "\nUse Mockgen to regenerate it",
			vim.log.levels.WARN
		)

		return
	end

	quick_execution = runner.new(
		tasks,
		function(execution)
			if execution.status == "running" then
				return
			end

			quick_execution = nil

			local result = execution.tasks[1]

			if execution.status == "completed" then
				notify(
					"Mock generated:\n"
					.. vim.fn.fnamemodify(
						result.destination,
						":~"
					)
				)

				return
			end

			local messages = {}

			for _, diagnostic in ipairs(
				result.diagnostics or {}
			) do
				if diagnostic.severity == "error" then
					messages[#messages + 1] =
						diagnostic.message

					if diagnostic.recommendation then
						messages[#messages + 1] =
							diagnostic.recommendation
					end
				end
			end

			if result.error then
				messages[#messages + 1] =
					result.error
			end

			notify(
				#messages > 0
				and table.concat(messages, "\n")
				or "Mock generation failed",
				vim.log.levels.ERROR
			)
		end
	)

	notify("Generating mock for " .. entry.name .. "...")

	quick_execution:start()
end

function M.generate()
	return M.open()
end

function M.select()
	return M.open()
end

function M.regenerate()
	local source_win = vim.api.nvim_get_current_win()

	local path = vim.api.nvim_buf_get_name(0)

	if path == "" then
		notify(
			"Open a generated mock file",
			vim.log.levels.WARN
		)

		return
	end

	local metadata = generator.get_metadata(path)

	if not metadata
		or metadata.version ~= 1
		or type(metadata.options) ~= "table" then
		notify(
			"No generation metadata found for this file",
			vim.log.levels.WARN
		)

		return
	end

	local options = vim.deepcopy(metadata.options)

	options.destination = path
	options.overwrite = true

	open_options(options, source_win)
end

function M.configure()
	require("go_tools.mockgen.config_view").open()
end

function M.open()
	local path = vim.api.nvim_buf_get_name(0)

	if path == "" then
		path = vim.fn.getcwd()
	end

	local root = interfaces.get_root(path)

	if not root then
		notify(
			"Go module not found",
			vim.log.levels.WARN
		)

		return
	end

	return require(
		"go_tools.mockgen.ui.application"
	).open({
		root = root,
		source_win = vim.api.nvim_get_current_win(),
	})
end

return M
