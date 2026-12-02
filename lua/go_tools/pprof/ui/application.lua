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

function M.open(benchmark, output, context)
	local metadata, rows = parser.parse(output)
	local application

	local session = {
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


	local function load_profile(context, target_tab)
		if session.switching
			or not application
			or not application:valid() then
			return false
		end

		session.switching = true

		require("go_tools.pprof").analyze(
			context,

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

		return footer .. "| C Settings | q Close"
	end

	application = ui.application({
		title = "Go Profiling",

		filetype = "govim-pprof",
		width = 0.95,
		height = 0.9,

		active = #rows > 0
			and "overview"
			or "raw",

		actions = {
			C = {
				handler = function()
					require("go_tools.pprof.config").open()
					return true
				end,
			},
			m = {
				handler = function(_, ctx)
					if session.switching then
						return false
					end

					if not metrics.available(
							session.context
						) then
						return false
					end

					metrics.select(
						session.context,
						function(updated)
							if not ctx.application:valid() then
								return
							end

							session.switching = true

							require("go_tools.pprof").analyze(
								updated,
								function(new_output, new_context)
									session.switching = false

									if not new_output
										or not ctx.application:valid() then
										return
									end

									local new_metadata, new_rows =
										parser.parse(new_output)

									session.output = new_output
									session.context = new_context
									session.metadata = new_metadata
									session.rows = new_rows
									session.source_request = session.source_request + 1
									session.source = nil
									session.source_error = nil
									session.source_loading = false

									ctx.application:render()
								end
							)
						end
					)

					return true
				end,
			},
		},

		tabs = {
			overview.tab(session, callbacks),
			functions.tab(session, callbacks),
			source_tab.tab(session, callbacks),
			raw.tab(session, callbacks),
			history_tab.tab(session, callbacks)
		},
	})
	return application
end

return M
