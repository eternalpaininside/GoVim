local M = {}

local ui = require("core.ui_v2")
local runner = require("go_tools.benchmark.runner")
local execution_tab = require("go_tools.benchmark.ui.execution")
local overview_tab = require("go_tools.benchmark.ui.overview")

function M.open(options)
	local application
	local timer = vim.uv.new_timer()

	local state = {
		mode = "formatted",
		run = runner.new(options),
	}

	local callbacks = {}

	local function stop_timer()
		if timer and not timer:is_closing() then
			timer:stop()
		end
	end

	local function start_timer()
		stop_timer()

		timer:start(
			0,
			200,
			vim.schedule_wrap(function()
				if not application
					or not application:valid() then
					stop_timer()
					return
				end

				application:render()

				if not state.run.session:is_running() then
					stop_timer()
				end
			end)
		)
	end

	local function start()
		runner.start(state.run)
		start_timer()
	end

	callbacks.stop = function()
		if not state.run.session:is_running() then
			return false
		end

		local ok, err = runner.stop(state.run)

		if not ok and err then
			vim.notify(
				tostring(err),
				vim.log.levels.ERROR
			)
		end

		return ok
	end

	callbacks.rerun = function()
		if state.run.session:is_running() then
			return false
		end

		state.run = runner.new(options)

		start()

		return true
	end

	application = ui.application({
		title = "Go Benchmark",
		filetype = "govim-benchmark",

		width = 0.95,
		height = 0.9,

		active = "execution",

		actions = {
			C = {
				handler = function()
					require(
						"go_tools.benchmark.config"
					).open()

					return true
				end,
			},
		},

		tabs = {
			execution_tab.tab(state, callbacks),
			overview_tab.tab(state),
		},

		on_close = function()
			if timer and not timer:is_closing() then
				timer:stop()
				timer:close()
			end

			if state.run.session:is_running() then
				runner.stop(state.run)
			end
		end,
	})

	start()

	return application
end

return M
