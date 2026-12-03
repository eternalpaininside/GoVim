local M = {}

local empty = require("go_tools.pprof.ui.empty")

function M.components(session)
	if not session.context then
		return empty.components()
	end

	local components = {
		{
			type = "heading",
			text = "RAW PPROF OUTPUT",
		},
		{
			type = "space",
		},
	}

	local lines = vim.split(
		session.output or "",
		"\n",
		{ plain = true }
	)

	for index, line in ipairs(lines) do
		components[#components + 1] = {
			type = "text",
			id = "raw:" .. index,
			text = line,
			color = "text",
		}
	end

	return components
end

function M.tab(session, callbacks)
	return {
		id = "raw",
		label = "Raw",
		navigation = "free",

		components = function()
			return M.components(session)
		end,

		footer = function()
			return "Tab Switch | j/k Move"
				.. callbacks.footer()
		end,
	}
end

return M
