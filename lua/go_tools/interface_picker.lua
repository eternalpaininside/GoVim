local M = {}

function M.select(buf, callback)

	local current_dir = vim.fs.dirname(
		vim.api.nvim_buf_get_name(buf)
	)

	require("core.ui").picker({ backend = "fzf", source = "lsp_live_workspace_symbols",
		prompt = "Interfaces> ",

		query = "",

		regex_filter = "%[Interface%]",

		winopts = {
			height = 0.45,
			width = 0.65,
		},

		actions = {
			["default"] = function(selected)
				local entry = selected and selected[1]

				if not entry then
					return
				end

				-- Удаляем ANSI-цвета
				entry = entry:gsub("\27%[[0-9;]*m", "")

				-- Извлекаем название интерфейса
				local name = entry:match(
					"Interface%]%s+([%w_%.%/]+)"
				)

				if not name then
					vim.notify(
						"Cannot extract interface name: " .. entry,
						vim.log.levels.WARN
					)
					return
				end

				callback(name)
			end,
			["ctrl-i"] = function()
				require("core.ui").input({ options = {
					prompt = "Interface: ",
				}, on_submit = callback })
			end,
		},
	})
end

return M
