local M = {}

local ui = require("core.ui_v2")

local overview = require("go_tools.duplicates.ui.overview")
local browser = require("go_tools.duplicates.ui.browser")
local history = require("go_tools.duplicates.ui.history_tab")

local valid_tabs = {
	overview = true,
	groups = true,
	files = true,
	packages = true,
	history = true,
}

function M.open(result, initial_tab)
	if not result then
		vim.notify(
			"No duplicate analysis results",
			vim.log.levels.WARN
		)

		return
	end

	if not valid_tabs[initial_tab] then
		initial_tab = "overview"
	end

	return ui.application({
		title = "Duplicate Detection",
		filetype = "go-duplicates",

		width = 0.95,
		height = 0.90,

		active = initial_tab,

		context = {
			root = result.root,
			source_win = vim.api.nvim_get_current_win(),
		},

		tabs = {
			overview.tab(result),
			browser.tab(result, "groups", "Groups"),
			browser.tab(result, "files", "Files"),
			browser.tab(result, "packages", "Packages"),
			history.tab(result),
		},
	})
end

return M
