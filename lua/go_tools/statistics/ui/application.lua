local M = {}

local ui = require("core.ui_v2")
local overview = require("go_tools.statistics.ui.overview")
local browser = require("go_tools.statistics.ui.browser")
local history = require("go_tools.statistics.history")
local history_tab = require("go_tools.statistics.ui.history_tab")
local comparison = require("go_tools.statistics.ui.comparison")
local settings = require("go_tools.statistics.ui.config")
local config = require("go_tools.statistics.config")

local function jump(path, row, col, context)
	local absolute = vim.fs.joinpath(
		context.root,
		path
	)

	if vim.fn.filereadable(absolute) ~= 1 then
		vim.notify(
			"Source file no longer exists",
			vim.log.levels.WARN
		)
		return
	end

	context.application:close()

	if vim.api.nvim_win_is_valid(context.source_win) then
		vim.api.nvim_set_current_win(
			context.source_win
		)
	end

	vim.cmd.edit(vim.fn.fnameescape(absolute))

	row = math.max(
		1,
		math.min(
			row or 1,
			vim.api.nvim_buf_line_count(0)
		)
	)

	local line = vim.api.nvim_buf_get_lines(
		0,
		row - 1,
		row,
		false
	)[1] or ""

	vim.api.nvim_win_set_cursor(0, {
		row,
		math.max(0, math.min(col or 0, #line)),
	})
end

function M.open(result)
	if not result then
		vim.notify(
			"No project statistics available",
			vim.log.levels.WARN
		)
		return
	end


	local session = {}

	local callbacks = {
		jump = jump,

		compare = function(entry, context, done)
			comparison.select(
				result.root,
				session,
				entry,
				context,
				done
			)
		end,

		open_snapshot = function(entry, context)
			local snapshot, err = history.load(entry)

			if not snapshot then
				vim.notify(
					err or "Cannot load snapshot",
					vim.log.levels.ERROR
				)
				return
			end

			context.application:close()

			if vim.api.nvim_win_is_valid(context.source_win) then
				vim.api.nvim_set_current_win(
					context.source_win
				)
			end

			M.open(snapshot)
		end,
	}

	return ui.application({
		title = "Project Statistics",
		filetype = "project-statistics",

		width = 0.95,
		height = 0.90,

		active = (config.get().default_tab or "Overview"):lower(),

		context = {
			root = result.root,
			source_win = vim.api.nvim_get_current_win(),
		},

		actions = {
			C = {
				handler = function ()
					settings.open()
				end
			},
		},

		tabs = {
			overview.tab(result, callbacks),

			browser.tab(
				result,
				"packages",
				"Packages",
				callbacks
			),

			browser.tab(
				result,
				"files",
				"Files",
				callbacks
			),

			comparison.tab(result, session),
			history_tab.tab(result, callbacks),
		},
	})
end

return M
