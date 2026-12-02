local M = {}

local ui = require("core.ui_v2")
local overview = require("go_tools.statistics.ui.overview")
local browser = require("go_tools.statistics.ui.browser")
local history = require("go_tools.statistics.history")
local history_tab = require("go_tools.statistics.ui.history_tab")
local comparison = require("go_tools.statistics.ui.comparison")
local settings = require("go_tools.statistics.ui.config")
local config = require("go_tools.statistics.config")
local tree = require("go_tools.statistics.ui.tree")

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

function M.open(result, options)
	options = options or {}
	if not result then
		vim.notify(
			"No project statistics available",
			vim.log.levels.WARN
		)
		return
	end


	local session = {}
	local function current_result()
		return result
	end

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

			result = snapshot

			local application = context.application

			application:replace_data("overview", result)

			application:replace_data(
				"packages",
				tree.build(result, "packages")
			)

			application:replace_data(
				"files",
				tree.build(result, "files")
			)

			application:switch("overview")
		end,
	}

	return ui.application({
		title = "Project Statistics",
		filetype = "project-statistics",

		width = 0.95,
		height = 0.90,

		active = options.active
			or (config.get().default_tab or "Overview"):lower(),
		context = {
			root = result.root,
			source_win = vim.api.nvim_get_current_win(),
		},

		actions = {
			r = {
				async = true,

				handler = function(_, context, done)
					if not options.refresh then
						done(false)
						return
					end

					options.refresh(result.root, function(data)
						local application = context.application

						if not data or not application:valid() then
							done(false)
							return
						end

						result = data

						application:replace_data(
							"overview",
							result
						)

						application:replace_data(
							"packages",
							tree.build(result, "packages")
						)

						application:replace_data(
							"files",
							tree.build(result, "files")
						)

						application:refresh("history")

						done(true)
					end)
				end,
			},

			S = {
				async = true,

				handler = function(_, context, done)
					vim.ui.input({
						prompt = "Snapshot name: ",
					}, function(name)
						if name == nil
							or not context.application:valid() then
							done(false)
							return
						end

						name = vim.trim(name)

						local ok, err = history.save(
							result,
							name ~= "" and name or nil
						)

						if ok then
							context.application:refresh("history")

							vim.notify(
								"Statistics snapshot saved"
							)
						end

						done(ok, err)
					end)
				end,
			},

			e = {
				handler = function()
					if options.export then
						options.export(result)
					end
				end,
			},

			C = {
				handler = function()
					settings.open()
				end,
			},
		},


		tabs = {
			overview.tab(current_result, callbacks),

			browser.tab(
				current_result,
				"packages",
				"Packages",
				callbacks
			),

			browser.tab(
				current_result,
				"files",
				"Files",
				callbacks
			),

			comparison.tab(result, session),
			history_tab.tab(current_result, callbacks),
		},
	})
end

return M
