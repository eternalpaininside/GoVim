local M = {}

local ns = vim.api.nvim_create_namespace("GoUsages")

local generations = {}

local query = [[
    (function_declaration
        name: (identifier) @symbol)

    (method_declaration
        name: (field_identifier) @symbol)

    (type_spec
        name: (type_identifier) @symbol)
]]

function M.refresh(buf)
	buf = buf or vim.api.nvim_get_current_buf()

	if not vim.api.nvim_buf_is_valid(buf) then
		return
	end

	if vim.bo[buf].filetype ~= "go" then
		return
	end

	local clients = vim.lsp.get_clients({
		bufnr = buf,
		name = "gopls",
	})

	local client = clients[1]

	if not client then
		return
	end

	if not client:supports_method(
			"textDocument/references"
		) then
		return
	end

	local ok, parser = pcall(
		vim.treesitter.get_parser, buf, "go"
	)

	if not ok then
		return
	end

	local tree = parser:parse()[1]

	if not tree then
		return
	end

	local ts_query = vim.treesitter.query.parse(
		"go", query
	)

	generations[buf] = (generations[buf] or 0) + 1

	local generation = generations[buf]
	local changedtick = vim.api.nvim_buf_get_changedtick(buf)

	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)

	for _, node in ts_query:iter_captures(
		tree:root(), buf
	) do
		local row, col = node:start()

		local line = vim.api.nvim_buf_get_lines(
			buf, row, row + 1, false
		)[1]

		local character = vim.str_utfindex(
			line,
			client.offset_encoding or "utf-16",
			col,
			false
		)

		local params = {
			textDocument = {
				uri = vim.uri_from_bufnr(buf),
			},

			position = {
				line = row,
				character = character,
			},

			context = {
				includeDeclaration = false,
			},
		}

		client:request(
			"textDocument/references",
			params,
			function(err, result)
				if err then
					return
				end

				result = result or {}

				if not vim.api.nvim_buf_is_valid(buf) then
					return
				end

				if generations[buf] ~= generation then
					return
				end

				if vim.api.nvim_buf_get_changedtick(buf)
					~= changedtick then
					return
				end

				local count = #result

				local text = count == 1
					and "1 usage"
					or count .. " usages"

				vim.api.nvim_set_hl(0, "GoUsageLens", {
					fg = "#565f89",
					italic = true,
					bold = false,
				})

				vim.api.nvim_buf_set_extmark(buf, ns, row, 0, {
					virt_lines = {
						{
							{ text, "GoUsageLens" },
						},
					},
					virt_lines_above = true,
				})
			end,
			buf
		)
	end
end

function M.clear(buf)
	buf = buf or vim.api.nvim_get_current_buf()

	generations[buf] = (generations[buf] or 0) + 1

	vim.api.nvim_buf_clear_namespace(
		buf, ns, 0, -1
	)
end

function M.setup()
	local function highlight()
		vim.schedule(function()
			vim.api.nvim_set_hl(0, "GoUsageLens", {
				fg = "#565f89",
				italic = true,
				bold = false,
			})
		end)
	end

	highlight()

	local group = vim.api.nvim_create_augroup(
		"GoUsageLens",
		{ clear = true }
	)

	vim.api.nvim_create_autocmd({
		"ColorScheme",
		"VimEnter",
		"BufEnter",
	}, {
		group = group,
		callback = highlight,
	})

	vim.api.nvim_create_autocmd("LspAttach", {
		group = group,

		callback = function(event)
			vim.defer_fn(function()
				M.refresh(event.buf)
			end, 500)
		end,
	})

	vim.api.nvim_create_autocmd({
		"BufWritePost",
		"BufEnter",
	}, {
		group = group,
		pattern = "*.go",

		callback = function(event)
			M.refresh(event.buf)
		end,
	})

	vim.api.nvim_create_autocmd("BufWipeout", {
		group = group,

		callback = function(event)
			generations[event.buf] = nil
		end,
	})
end

return M
