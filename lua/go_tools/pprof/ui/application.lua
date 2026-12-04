local M = {}

local ui = require("core.ui_v2")

local parser = require("go_tools.pprof.parser")
local metrics = require("go_tools.pprof.metrics")
local overview = require("go_tools.pprof.ui.overview")
local functions = require("go_tools.pprof.ui.functions")
local raw = require("go_tools.pprof.ui.raw")
local source = require("go_tools.pprof.source")
local source_tab = require("go_tools.pprof.ui.source")
local history_tab = require("go_tools.pprof.ui.history_tab")
local runner = require("go_tools.pprof.runner")
local execution_tab = require("go_tools.pprof.ui.execution")

function M.open(benchmark, output, context, options)
	options = options or {}

	local metadata, rows = {}, {}

	if output then
		metadata, rows = parser.parse(output)
	end

	local application
	local timer = vim.uv.new_timer()
	local session = {
		cwd = options.cwd
			or (context and context.cwd)
			or vim.fn.getcwd(),
		run = options.run and runner.new(options.run) or nil,

		benchmark = benchmark,
		output = output,
		context = context,

		metadata = metadata,
		rows = rows,

		hide_runtime = false,
		switching = false,

		source = nil,
		source_loading = false,
		source_error = nil,
		source_request = 0,
	}

	local callbacks = {}

	local function stop_timer()
		if not timer:is_closing() then
			timer:stop()
		end
	end

	local function update_result()
		local run = session.run

		if run.status ~= "completed" then
			return
		end

		session.benchmark = run.context.benchmark
		session.context = run.context
		session.output = run.output

		session.metadata, session.rows =
			parser.parse(run.output)

		session.source_request = session.source_request + 1

		session.source = nil
		session.source_error = nil
		session.source_loading = false
	end

	local function start()
		if not session.run then
			return false
		end

		runner.start(session.run)

		stop_timer()

		timer:start(0, 200, vim.schedule_wrap(function()
			if not application or not application:valid() then
				stop_timer()
				return
			end

			if not runner.is_running(session.run) then
				update_result()
				stop_timer()
			end

			application:render()
		end))

		return true
	end

	callbacks.stop = function()
		if not session.run then
			return false
		end

		local ok, err = runner.stop(session.run)

		if not ok and err then
			vim.notify(tostring(err), vim.log.levels.ERROR)
		end

		return ok
	end

	callbacks.rerun = function()
		if not session.run
			or runner.is_running(session.run)
			or session.switching then
			return false
		end

		session.run = runner.new(session.run.options)

		return start()
	end

	callbacks.overview = function()
		if not session.context then
			return false
		end

		application:switch("overview")

		return false
	end


	local function load_profile(profile_context, target_tab)
		if session.switching
			or not application
			or not application:valid()
			or (session.run and runner.is_running(session.run)) then
			return false
		end

		session.switching = true

		require("go_tools.pprof").analyze(
			profile_context,

			function(new_output, new_context)
				session.switching = false

				if not new_output
					or not application:valid() then
					return
				end

				local new_metadata, new_rows =
					parser.parse(new_output)

				session.benchmark =
					new_context.benchmark

				session.output = new_output
				session.context = new_context
				session.metadata = new_metadata
				session.rows = new_rows

				session.source_request =
					session.source_request + 1

				session.source = nil
				session.source_error = nil
				session.source_loading = false

				if target_tab then
					application:switch(target_tab)
				end

				application:render()
				application.screen:focus()

				if target_tab then
					require("core.ui_v2.navigation").first(application.screen)
				end
			end
		)

		return true
	end

	callbacks.load_profile = function(profile)
		return load_profile(profile, "overview")
	end

	callbacks.source = function(row)
		if not application or not application:valid() then
			return
		end

		session.source_request =
			session.source_request + 1

		local request = session.source_request

		session.source = nil
		session.source_error = nil
		session.source_loading = true

		application:switch("source")
		application:render()

		source.load(
			session.context,
			row,
			function(result, err)
				if not application:valid()
					or request ~= session.source_request then
					return
				end

				session.source_loading = false
				session.source = result
				session.source_error = err

				application:render()

				if application:active().definition.id
					== "source" then
					application.screen:select_first()
				end
			end
		)
	end

	callbacks.jump = function(row)
		local target = source.jump(
			row,
			session.context
		)

		if target then
			application:close()
			vim.api.nvim_set_current_win(target)
		end
	end

	callbacks.footer = function()
		local footer = ""

		if metrics.available(session.context) then
			footer = footer .. " | m Metric"
		end

		return footer .. "| H History | C Settings | q Close"
	end

	application = ui.application({
		title = "Go Profiling",

		filetype = "govim-pprof",
		width = 0.95,
		height = 0.9,

		active = options.active
			or (#rows > 0
				and "overview"
				or "raw"),

		on_close = function()
			if not timer:is_closing() then
				timer:stop()
				timer:close()
			end

			if session.run and runner.is_running(session.run) then
				runner.stop(session.run)
			end
		end,

		actions = {
			H = {
				handler = function()
					application:switch("history")
					return false
				end,
			},
			C = {
				handler = function()
					require("go_tools.pprof.config").open()
					return true
				end,
			},
			m = {
				handler = function()
					if session.switching then
						return false
					end

					if not metrics.available(session.context) then
						return false
					end

					metrics.select(
						session.context,
						function(updated)
							if not application:valid() then
								return
							end

							load_profile(updated)
						end
					)

					return false
				end,
			},
		},

		tabs = {
			execution_tab.tab(session, callbacks),
			overview.tab(session, callbacks),
			functions.tab(session, callbacks),
			source_tab.tab(session, callbacks),
			raw.tab(session, callbacks),
			history_tab.tab(session, callbacks)
		},
	})
	if session.run then
		start()
	end

	return application
end

return M
