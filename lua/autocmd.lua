local ag = vim.api.nvim_create_augroup
local ide_group = vim.api.nvim_create_augroup(
	"IDEFeatures",
	{ clear = true }
)

-- Automatic linting
vim.api.nvim_create_autocmd({
	"BufWritePost",
	"InsertLeave",
}, {
	group = ide_group,
	callback = function()
		require("lint").try_lint()
	end,
})

-- LSP features
vim.api.nvim_create_autocmd("LspAttach", {
	group = ide_group,

	callback = function(event)
		local bufnr = event.buf
		local client = vim.lsp.get_client_by_id(
			event.data.client_id
		)

		if not client then
			return
		end

		-- Inlay hints
		if client:supports_method(
				"textDocument/inlayHint"
			) then
			vim.lsp.inlay_hint.enable(true, {
				bufnr = bufnr,
			})
		end

		-- Highlight symbol usages
		if client:supports_method(
				"textDocument/documentHighlight"
			) then
			vim.api.nvim_create_autocmd({
				"CursorHold",
				"CursorHoldI",
			}, {
				group = ide_group,
				buffer = bufnr,
				callback = vim.lsp.buf.document_highlight,
			})

			vim.api.nvim_create_autocmd({
				"CursorMoved",
				"CursorMovedI",
			}, {
				group = ide_group,
				buffer = bufnr,
				callback = vim.lsp.buf.clear_references,
			})
		end
	end,
})

local highlight_group = ag('YankHighlight', { clear = true })

vim.api.nvim_create_autocmd('TextYankPost', {
	pattern = '*',
	callback = function()
		vim.highlight.on_yank({ timeout = 400 })
	end,
	group = highlight_group,
})

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "go", "lua" },
	callback = function()
		pcall(vim.treesitter.start)
	end,
})

vim.opt.updatetime = 1500

vim.api.nvim_create_autocmd("CursorHold", {
	callback = function()
		local clients = vim.lsp.get_clients({ bufnr = 0 })

		for _, client in ipairs(clients) do
			if client:supports_method("textDocument/hover") then
				vim.lsp.buf.hover({
					border = "rounded",
					focusable = false,
					focus = false,
				})
				return
			end
		end
	end,
})

-- Autosave

local autosave_group = vim.api.nvim_create_augroup(
    "AutoSave",
    { clear = true }
)

local function autosave(event)
    if vim.g.test_autosave_disabled then
        return
    end

    local buf = event.buf

    vim.schedule(function()
        if vim.g.test_autosave_disabled then
            return
        end

        if not vim.api.nvim_buf_is_valid(buf)
            or not vim.api.nvim_buf_is_loaded(buf)
        then
            return
        end

        local bo = vim.bo[buf]

        if not bo.modified
            or not bo.modifiable
            or bo.readonly
            or bo.buftype ~= ""
            or vim.api.nvim_buf_get_name(buf) == ""
        then
            return
        end

        if vim.api.nvim_buf_line_count(buf) == 1
            and vim.api.nvim_buf_get_lines(
                buf, 0, 1, false
            )[1] == ""
        then
            return
        end

        vim.api.nvim_buf_call(buf, function()
            vim.cmd("silent update")
        end)
    end)
end

vim.api.nvim_create_autocmd({
    "InsertLeave",
    "FocusLost",
}, {
    group = autosave_group,
    callback = autosave,
})
vim.api.nvim_set_hl(0, "UfoFoldedEllipsis", {
	fg = "#7aa2f7",
	bg = "#292e42",
})

vim.api.nvim_set_hl(0, "Folded", {
	bg = "NONE",
})

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "go", "lua" },
	callback = function()
		vim.opt_local.foldcolumn = "1"
	end,
})

local format_ns = vim.api.nvim_create_namespace("GoFormatHighlight")

vim.api.nvim_set_hl(0, "GoFormatSpecifier", {
	fg = "#ff9e64",
	bold = true,
})

local string_query

local function get_string_query()
	if string_query then
		return string_query
	end

	local ok, query = pcall(vim.treesitter.query.parse, "go", [[
        (interpreted_string_literal) @string
        (raw_string_literal) @string
    ]])

	if not ok then
		return nil
	end

	string_query = query

	return string_query
end

local function highlight_go_formats(buf)
	vim.api.nvim_buf_clear_namespace(buf, format_ns, 0, -1)

	local ok, parser = pcall(vim.treesitter.get_parser, buf, "go")

	if not ok then
		return
	end

	local query = get_string_query()

	if not query then
		return
	end

	local tree = parser:parse()[1]

	if not tree then
		return
	end

	for _, node in query:iter_captures(tree:root(), buf) do
		local row, col = node:start()
		local value = vim.treesitter.get_node_text(node, buf)

		-- PostgreSQL positional parameters
		local line_row = row

		for _, line in ipairs(vim.split(value, "\n", { plain = true })) do
			local line_col = line_row == row and col or 0

			for first, last in line:gmatch("()%$[1-9]%d*()") do
				vim.api.nvim_buf_set_extmark(buf, format_ns,
					line_row,
					line_col + first - 1,
					{
						end_col = line_col + last - 1,
						hl_group = "GoFormatSpecifier",
						priority = 200,
					}
				)
			end

			line_row = line_row + 1
		end

		if not value:find("\n", 1, true) then
			local function highlight(first, last)
				vim.api.nvim_buf_set_extmark(buf, format_ns, row, col + first - 1, {
					end_col = col + last,
					hl_group = "GoFormatSpecifier",
					priority = 200,
				})
			end

			local pos = 1

			while true do
				local first, last = value:find(
					"%%[#0%+%- %.%d%*%[%]]*[vTtbcdoOxXUeEfFgGspqw%%]",
					pos
				)

				if not first then
					break
				end

				highlight(first, last)
				pos = last + 1
			end

			if value:find("2006", 1, true)
				or value:find("15:04", 1, true)
			then
				for _, pattern in ipairs({
					"2006", "01", "02",
					"15", "04", "05",
					"MST", "Z07:00",
					"%.0+", "%.9+",
				}) do
					for first, last in value:gmatch(
						"()" .. pattern .. "()"
					) do
						highlight(first, last - 1)
					end
				end
			end
		end
	end
end

vim.api.nvim_create_autocmd({
	"BufEnter",
	"TextChanged",
	"TextChangedI",
}, {
	pattern = "*.go",
	callback = function(event)
		highlight_go_formats(event.buf)
	end,
})

-- Allow Treesitter injections inside Go strings
local function fix_go_highlights()
	vim.api.nvim_set_hl(0, "@lsp.type.string.go", {
		link = "NONE",
	})
end

vim.api.nvim_create_autocmd({
	"ColorScheme",
	"LspAttach",
}, {
	callback = fix_go_highlights,
})

fix_go_highlights()

local coverage_group =
	vim.api.nvim_create_augroup(
		"GoCoverageRestore",
		{ clear = true }
	)

vim.api.nvim_create_autocmd("BufEnter", {
	group = coverage_group,
	pattern = "*.go",

	callback = function(args)
		local root = vim.fs.root(
			args.buf,
			"go.mod"
		)

		if not root then
			return
		end

		root = vim.uv.fs_realpath(root)
			or root

		require("go_tools.coverage").auto_restore(root)
	end,
})
