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

	local settings = planner.defaults()

	settings.destination_strategy = "auto"
	settings.file_strategy = "interface"
	settings.overwrite = false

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
