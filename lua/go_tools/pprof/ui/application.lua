local M = {}

local ui = require("core.ui_v2")

local parser = require("go_tools.pprof.parser")
local metrics = require("go_tools.pprof.metrics")

local overview = require("go_tools.pprof.ui.overview")
local functions = require("go_tools.pprof.ui.functions")
local raw = require("go_tools.pprof.ui.raw")

function M.open(benchmark, output, context)
	local metadata, rows = parser.parse(output)

	local session = {
		benchmark = benchmark,
		output = output,
		context = context,

		metadata = metadata,
		rows = rows,

		hide_runtime = false,
		switching = false,
	}

	local callbacks = {}

	callbacks.source = function(row, screen)
		require("go_tools.pprof.source").open(
			session.context,
			row,
			screen.window.win
		)
	end

	callbacks.footer = function()
		local footer = ""

		if metrics.available(session.context) then
			footer = footer .. " | m Metric"
		end

		return footer .. " | q Close"
	end

	return ui.application({
		title = "Go Profiling",

		filetype = "govim-pprof",
		width = 0.95,
		height = 0.9,

		active = #rows > 0
			and "overview"
			or "raw",

		actions = {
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
			raw.tab(session, callbacks),
		},
	})
end

return M
