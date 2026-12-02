local M = {}

local ui = require("core.ui_v2")
local runner = require("go_tools.benchmark.runner")
local execution_tab = require("go_tools.benchmark.ui.execution")
local overview_tab = require("go_tools.benchmark.ui.overview")
local comparison_tab = require("go_tools.benchmark.ui.comparison")
local benchstat = require("go_tools.benchmark.benchstat")
local benchstat_parser = require("go_tools.benchmark.benchstat_parser")
local history_tab = require("go_tools.benchmark.ui.history")

function M.open(options)
	local project_path = options.cwd
	local application
	local timer = vim.uv.new_timer()

	local state = {
		mode = "formatted",
		run = runner.new(options),

		comparison = {
			mode = "formatted",

			baseline = nil,
			candidate = nil,

			loading = false,
			error = nil,

			output = nil,
			sections = {},

			request = 0,
		},
	}

	local callbacks = {}

	local function compare()
		local comparison = state.comparison

		comparison.request = comparison.request + 1

		local request = comparison.request

		comparison.error = nil
		comparison.output = nil
		comparison.sections = {}
		comparison.loading = false

		if not comparison.baseline
			or not comparison.candidate then
			application:render()
			return
		end

		comparison.loading = true

		application:render()

		benchstat.run(
			comparison.baseline,
			comparison.candidate,

			function(result, err)
				if not application:valid()
					or request ~= comparison.request then
					return
				end

				comparison.loading = false
				comparison.error = err

				if result then
					comparison.output = result.output

					comparison.metadata,
					comparison.sections =
						benchstat_parser.parse(result.csv)
				end

				application:render()
			end
		)
	end

	local function select_result(field, title)
		local comparison = state.comparison

		local exclude = field == "baseline"
			and comparison.candidate
			or comparison.baseline

		local items = {}

		for _, result in ipairs(
			benchstat.list(project_path)
		) do
			if not exclude
				or result.path ~= exclude.path then
				items[#items + 1] = result
			end
		end

		if #items == 0 then
			vim.notify(
				"No available benchmark results",
				vim.log.levels.WARN
			)

			return false
		end

		vim.ui.select(items, {
			prompt = title,

			format_item = function(item)
				return item.name
			end,
		}, function(item)
			if not item or not application:valid() then
				return
			end

			comparison[field] = item

			compare()
		end)

		return false
	end

	callbacks.baseline = function()
		return select_result(
			"baseline",
			"Select baseline"
		)
	end

	callbacks.candidate = function()
		return select_result(
			"candidate",
			"Select target"
		)
	end

	local function select_history_result(field, result)
		if not result then
			return false
		end

		local comparison = state.comparison

		local opposite = field == "baseline"
			and "candidate" or "baseline"

		if comparison[opposite]
			and comparison[opposite].path == result.path then
			comparison[opposite] = nil
		end

		comparison[field] = result

		application:switch("comparison")
		compare()

		return false
	end

	callbacks.history_baseline = function(result)
		return select_history_result("baseline", result)
	end

	callbacks.history_candidate = function(result)
		return select_history_result("candidate", result)
	end

	callbacks.history_delete = function(result)
		if not result then
			return false
		end

		vim.ui.select({ "Cancel", "Delete" }, {
			prompt = "Delete " .. result.name .. "?",
		}, function(choice)
			if choice ~= "Delete"
				or not application:valid() then
				return
			end

			if vim.fn.delete(result.path) ~= 0 then
				vim.notify(
					"Cannot delete result",
					vim.log.levels.ERROR
				)
				return
			end

			for _, field in ipairs({
				"baseline", "candidate",
			}) do
				local selected = state.comparison[field]

				if selected and selected.path == result.path then
					state.comparison[field] = nil
				end
			end

			compare()
		end)

		return false
	end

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

		active = options.active or "execution",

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
			comparison_tab.tab(state, callbacks),
			history_tab.tab(state, callbacks)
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

	if options.autostart ~= false then
		start()
	end

	return application
end

return M
