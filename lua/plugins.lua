-- 1
vim.pack.add({
	{ src = "https://github.com/folke/tokyonight.nvim" },
})

require("tokyonight").setup({})

-- 2
vim.pack.add({
	{ src = "https://github.com/mason-org/mason.nvim" },
})

require("mason").setup({})

-- 3
vim.pack.add({
	{ src = "https://github.com/nvim-lualine/lualine.nvim" },
})

require("lualine").setup({
	options = {
		theme = "tokyonight",
		icons_enabled = true,
		component_separators = { left = "│", right = "│" },
		section_separators = { left = "", right = "" },
		globalstatus = true,

		disabled_filetypes = {
			winbar = {
				"snacks_dashboard",
				"snacks_picker_list",
				"snacks_picker_input",
				"snacks_picker_preview",
				"Outline",
				"Trouble",
			},
		}
	},

	sections = {
		lualine_a = { "mode" },
		lualine_b = { "branch", "diff", "diagnostics" },

		lualine_c = {
			{
				"filename",
				path = 1,
				symbols = {
					modified = " [+]",
					readonly = " 🔒",
					unnamed = "[No Name]",
				},
			},
		},

		lualine_x = { "encoding", "filetype" },

		lualine_y = {
			{
				function()
					local current = vim.fn.line(".")
					local total = vim.fn.line("$")
					return string.format("%d / %d", current, total)
				end,
			},
		},

		lualine_z = { "location" },
	},
	winbar = {
		lualine_c = {
			{
				"navic",
				color_correction = nil,
			},
		},
	},
	inactive_winbar = {
		lualine_c = {
			{
				"navic",
				color_correction = nil,
			},
		},
	},
})

-- 4
vim.pack.add({
	{ src = "https://github.com/ibhagwan/fzf-lua" },
})

local actions = require('fzf-lua.actions')
require('fzf-lua').setup({
	winopts = { backdrop = 85 },
	keymap = {
		builtin = {
			["<C-f>"] = "preview-page-down",
			["<C-b>"] = "preview-page-up",
			["<C-p>"] = "toggle-preview",
		},
		fzf = {
			["ctrl-a"] = "toggle-all",
			["ctrl-t"] = "first",
			["ctrl-g"] = "last",
			["ctrl-d"] = "half-page-down",
			["ctrl-u"] = "half-page-up",
		}
	},
	actions = {
		files = {
			["ctrl-q"] = actions.file_set_to_qf,
			["ctrl-n"] = actions.toggle_ignore,
			["ctrl-h"] = actions.toggle_hidden,
			["enter"] = actions.file_edit_or_qf,
		}
	}
})

-- 5
vim.pack.add({
	{ src = "https://github.com/saghen/blink.cmp", version = vim.version.range("^1") },
})

require('blink.cmp').setup({
	fuzzy = { implementation = 'prefer_rust_with_warning' },
	signature = { enabled = true },
	keymap = {
		preset = "default",
		["<C-space>"] = {},
		["<C-p>"] = {},
		["<Tab>"] = {},
		["<S-Tab>"] = {},
		["<C-y>"] = { "show", "show_documentation", "hide_documentation" },
		["<C-n>"] = { "select_and_accept" },
		["<C-k>"] = { "select_prev", "fallback" },
		["<C-j>"] = { "select_next", "fallback" },
		["<C-b>"] = { "scroll_documentation_up", "fallback" },
		["<C-f>"] = { "scroll_documentation_down", "fallback" },
		["<C-l>"] = { "snippet_forward", "fallback" },
		["<C-h>"] = { "snippet_backward", "fallback" },
	},

	appearance = {
		nerd_font_variant = "normal",
	},

	completion = {
		documentation = {
			auto_show = true,
			auto_show_delay_ms = 200,
		}
	},

	cmdline = {
		keymap = {
			preset = "inherit",
			['<CR>'] = { 'accept_and_enter', 'fallback' },
		},
	},

	sources = { default = { "lsp", "path", "snippets", "buffer" } }
})

-- 6
vim.pack.add({
	{ src = "https://github.com/folke/snacks.nvim" },
})

local function copy_file_to_clipboard(picker, item)
	item = item or (picker and picker:current())

	if not item or not item.file then
		vim.notify("No file selected", vim.log.levels.WARN)
		return
	end

	local file = vim.fn.fnamemodify(item.file, ":p")

	if vim.fn.filereadable(file) == 0 then
		vim.notify("File not found: " .. file, vim.log.levels.ERROR)
		return
	end

	local script = [[
import AppKit
import Foundation

let path = CommandLine.arguments[1]
let url = URL(fileURLWithPath: path)
let pb = NSPasteboard.general

pb.clearContents()

let item = NSPasteboardItem()
item.setString(url.absoluteString, forType: .fileURL)
item.setPropertyList([path], forType: NSPasteboard.PasteboardType("NSFilenamesPboardType"))

if !pb.writeObjects([item]) {
    fputs("Failed to copy file", stderr)
    exit(1)
}
]]

	vim.fn.system({ "swift", "-e", script, file })

	if vim.v.shell_error ~= 0 then
		vim.notify("Failed to copy file", vim.log.levels.ERROR)
		return
	end

	vim.notify(
		"Copied file: " .. vim.fn.fnamemodify(file, ":t"),
		vim.log.levels.INFO
	)
end

require("snacks").setup({
	dashboard = {
		enabled = true,

		preset = {
			header = (function()
				local lines = vim.split([[
██████╗  █████╗ ██╗  ██╗ █████╗ ██████╗      ██████╗  ██████╗ ██████╗  ██████╗
██╔══██╗██╔══██╗██║  ██║██╔══██╗██╔══██╗    ██╔════╝ ██╔═══██╗██╔══██╗ ██╔══██╗
██████╔╝███████║███████║███████║██████╔╝    ██║      ██║   ██║██████╔╝ ██████╔╝
██╔══██╗██╔══██║██╔══██╗██╔══██╗██╔══██╗    ██║      ██║   ██║██╔══██╗ ██╔═══╝
██████╔╝██║  ██║██║  ██║██║  ██║██║  ██║    ╚██████╗ ╚██████╔╝██║  ██║ ██║
╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═╝     ╚═════╝  ╚═════╝ ╚═╝  ╚═╝ ╚═╝
]], "\n", { trimempty = true })

				local max_width = 0

				for _, line in ipairs(lines) do
					max_width = math.max(max_width, vim.fn.strdisplaywidth(line))
				end

				for i, line in ipairs(lines) do
					lines[i] = line .. string.rep(" ", max_width - vim.fn.strdisplaywidth(line))
				end

				return table.concat(lines, "\n")
			end)(),
		},

		sections = {
			{ section = "header", align = "left", indent = 0 },
			{ section = "keys",   gap = 1,        padding = 1 },
			{
				text = string.format(
					"⚡️ Neovim loaded in %.2f ms",
					vim.fn.reltimefloat(vim.fn.reltime(vim.g.start_time)) * 1000
				),
				align = "center",
				padding = 1,
			},
		},
	},

	explorer = {
		enabled = true,
		replace_netrw = true,
	},

	picker = {
		actions = {
			copy_file_to_clipboard = copy_file_to_clipboard,
		},
		sources = {
			explorer = {
				hidden = false,
				ignored = false,
				git_status = true,
				git_untracked = true,

				win = {
					input = {
						keys = {
							["<Esc>"] = "close",
						},
					},

					list = {
						keys = {
							["<leader>fb"] = {
								"copy_file_to_clipboard",
								mode = { "n" },
								desc = "Copy file to clipboard",
							},
						},
					},
				},
			},
		},
	},

	styles = {},

	icons = {
		explorer = {
			dir = "󰉋",
			dir_open = "󰝰",
			file = "󰈔",
		},

		git = {
			enabled = true,
			modified = "●",
			added = "✚",
			deleted = "✖",
			renamed = "➜",
			untracked = "?",
			ignored = "◌",
			staged = "✓",
			unmerged = "!",
		},
	},
})

-- 7
vim.pack.add({
	{ src = "https://github.com/nvim-tree/nvim-web-devicons" },
})

require("nvim-web-devicons").setup({
	default = true,
})

-- 8
vim.pack.add({
	{ src = "https://github.com/HiPhish/rainbow-delimiters.nvim" },
})

vim.g.rainbow_delimiters = {
	strategy = {
		[""] = "rainbow-delimiters.strategy.global",
	},
	query = {
		[""] = "rainbow-delimiters",
	},
	highlight = {
		"RainbowDelimiterRed",
		"RainbowDelimiterYellow",
		"RainbowDelimiterBlue",
		"RainbowDelimiterOrange",
		"RainbowDelimiterGreen",
		"RainbowDelimiterViolet",
		"RainbowDelimiterCyan",
	},
}

-- 9
vim.pack.add({
	{ src = "https://github.com/lukas-reineke/indent-blankline.nvim" },
})

require("ibl").setup({
	indent = {
		char = "│",
	},
	scope = {
		enabled = true,
		show_start = true,
		show_end = true,
	},
})

-- 10
vim.pack.add({
	{ src = "https://github.com/MunifTanjim/nui.nvim" },
	{ src = "https://github.com/rcarriga/nvim-notify" },
	{ src = "https://github.com/folke/noice.nvim" },
})

require("noice").setup({
	cmdline = {
		enabled = true,
		view = "cmdline_popup",
		opts = {
			position = {
				row = "25%",
				col = "50%",
			},
		},
	},

	routes = {
		{
			filter = {
				event = "notify",
				find = "No information available",
			},
			opts = {
				skip = true,
			},
		},
	},

	popupmenu = {
		enabled = true,
		backend = "nui",
	},

	messages = {
		enabled = false,
	},
})

-- 11
vim.pack.add({
	{ src = "https://github.com/nvim-treesitter/nvim-treesitter" },
})

require("nvim-treesitter").install({
	"go",
	"gomod",
	"gosum",
	"rust",
	"lua",
})

-- 12
vim.pack.add({
	{ src = "https://github.com/akinsho/bufferline.nvim" },
})

require("bufferline").setup({
	options = {
		mode = "buffers",
		style_preset = require("bufferline").style_preset.default,

		separator_style = "slant",
		show_buffer_close_icons = true,
		show_close_icon = false,

		diagnostics = "nvim_lsp",

		numbers = "none",
		max_name_length = 35,
		max_prefix_length = 25,

		name_formatter = function(buf)
			local path = vim.fn.fnamemodify(buf.path, ":.")
			return path
		end,

		offsets = {
			{
				filetype = "snacks_layout_box",
				highlight = "Directory",
				separator = true,
			},
		},
	},
})

-- 13
vim.pack.add({
	{ src = "https://github.com/MTDL9/vim-log-highlighting" },
})

vim.filetype.add({
	extension = {
		log = "log",
		logs = "logs",
	},
})

-- 14
vim.pack.add({
	{ src = "https://github.com/kevinhwang91/promise-async" },
	{ src = "https://github.com/kevinhwang91/nvim-ufo" },
})

require("ufo").setup({
	provider_selector = function()
		return { "treesitter", "indent" }
	end,

	fold_virt_text_handler = function(virtText)
		local result = {}

		for _, chunk in ipairs(virtText) do
			table.insert(result, chunk)
		end

		table.insert(result, {
			"  ...  ",
			"UfoFoldedEllipsis",
		})

		return result
	end,
})

-- 15
vim.pack.add({
	{ src = "https://github.com/hedyhli/outline.nvim" },
})

require("outline").setup({
	outline_window = {
		position = "right",
		width = 25,
		relative_width = true,
		auto_close = false,
		show_numbers = false,
		show_relative_numbers = false,
	},
	outline_items = {
		show_symbol_details = true,
	},
})

-- 16
vim.pack.add({
	{ src = "https://github.com/SmiteshP/nvim-navic" },
})

require("nvim-navic").setup({
	highlight = true,
	separator = " › ",
	depth_limit = 5,
	depth_limit_indicator = "...",
	lsp = {
		auto_attach = true,
	},
})

-- 17
vim.pack.add({
	{ src = "https://github.com/nvim-treesitter/nvim-treesitter-context" },
})

require("treesitter-context").setup({
	enable = true,
	max_lines = 4,
	min_window_height = 15,
	line_numbers = true,
	multiline_threshold = 1,
	trim_scope = "outer",
	mode = "cursor",
	separator = "─",
})

-- 18
vim.pack.add({
	{ src = "https://github.com/folke/which-key.nvim" },
})

require("which-key").setup({
	preset = "modern",
	delay = 400,
})

-- 19
vim.pack.add({
	{ src = "https://github.com/lewis6991/gitsigns.nvim" },
})

require("gitsigns").setup({
	signs = {
		add          = { text = "│" },
		change       = { text = "│" },
		delete       = { text = "󰍵" },
		topdelete    = { text = "󰍵" },
		changedelete = { text = "│" },
		untracked    = { text = "┆" },
	},

	signcolumn = true,
	numhl = false,
	linehl = false,

	current_line_blame = true,

	current_line_blame_opts = {
		virt_text = true,
		virt_text_pos = "eol",
		delay = 500,
	},

	preview_config = {
		border = "rounded",
	},
})

-- 20
vim.pack.add({
	{ src = "https://github.com/nvim-lua/plenary.nvim" },
	{ src = "https://github.com/sindrets/diffview.nvim" },
})

require("diffview").setup({
	enhanced_diff_hl = true,
	use_icons = true,
})

-- 21
vim.pack.add({
	{ src = "https://github.com/folke/trouble.nvim" },
})

require("trouble").setup({
	auto_close = true,
	auto_preview = true,
	focus = true,
	follow = true,

	win = {
		position = "bottom",
		size = 12,
	},
})

-- 22
vim.pack.add({
	{ src = "https://github.com/folke/todo-comments.nvim" },
})

require("todo-comments").setup({
	signs = true,
	sign_priority = 8,
	highlight = {
		multiline = true,
		keyword = "wide",
		after = "fg",
	},
})

-- 23
vim.pack.add({
	{ src = "https://github.com/petertriho/nvim-scrollbar" },
})

require("scrollbar").setup({
	scrollbar = {
		show = true,
	},
})

-- 24
vim.pack.add({
	{ src = "https://github.com/windwp/nvim-autopairs" },
})

require("nvim-autopairs").setup({
	check_ts = true,
	enable_check_bracket_line = true,
})

-- 25
vim.pack.add({
	{ src = "https://github.com/kylechui/nvim-surround" },
})

require("nvim-surround").setup({})

-- 26
vim.pack.add({
	{ src = "https://github.com/stevearc/conform.nvim" },
})

require("conform").setup({
	formatters_by_ft = {
		go = { "goimports", "gofumpt" },
		lua = { "stylua" },
		rust = { "rustfmt" },
		python = { "ruff_format" },
		json = { "prettier" },
		yaml = { "prettier" },
		html = { "prettier" },
		css = { "prettier" },
	},

	format_on_save = {
		timeout_ms = 1000,
		lsp_format = "fallback",
	},
})

-- 27
vim.pack.add({
	{ src = "https://github.com/mfussenegger/nvim-dap" },
	{ src = "https://github.com/nvim-neotest/nvim-nio" },
	{ src = "https://github.com/rcarriga/nvim-dap-ui" },
	{ src = "https://github.com/leoluz/nvim-dap-go" },
})

local dap = require("dap")
local dapui = require("dapui")

require("dap-go").setup({})
dapui.setup({})

dap.listeners.after.event_initialized["dapui"] = function()
	dapui.open()
end

dap.listeners.before.event_terminated["dapui"] = function()
	dapui.close()
end

dap.listeners.before.event_exited["dapui"] = function()
	dapui.close()
end

vim.fn.sign_define("DapBreakpoint", {
	text = "●",
	texthl = "DiagnosticError",
})

vim.fn.sign_define("DapStopped", {
	text = "▶",
	texthl = "DiagnosticWarn",
	linehl = "Visual",
})

-- 28
vim.pack.add({
	{ src = "https://github.com/nvim-neotest/neotest" },
	{ src = "https://github.com/fredrikaverpil/neotest-golang" },
})

require("neotest").setup({
	adapters = {
		require("neotest-golang")({}),
	},

	summary = {
		enabled = true,
		animated = true,
	},

	output = {
		enabled = true,
		open_on_run = false,
	},

	diagnostic = {
		enabled = true,
	},
})

-- 29
vim.pack.add({
	{ src = "https://github.com/stevearc/overseer.nvim" },
})

require("overseer").setup({})

-- 30
vim.pack.add({
	{ src = "https://github.com/tpope/vim-dadbod" },
	{ src = "https://github.com/kristijanhusak/vim-dadbod-ui" },
	{ src = "https://github.com/kristijanhusak/vim-dadbod-completion" },
})

vim.g.db_ui_use_nerd_fonts = 1
vim.g.db_ui_winwidth = 35
vim.g.db_ui_show_database_icon = 1

-- 31
vim.pack.add({
	{ src = "https://github.com/folke/flash.nvim" },
})

require("flash").setup({})

-- 32
vim.pack.add({
	{ src = "https://github.com/MagicDuck/grug-far.nvim" },
})

require("grug-far").setup({})

-- 33
vim.pack.add({
	{ src = "https://github.com/ThePrimeagen/refactoring.nvim" },
})

require("refactoring").setup({})

-- 34
vim.pack.add({
	{ src = "https://github.com/mfussenegger/nvim-lint" },
})

require("lint").linters_by_ft = {
	go = { "golangcilint" },
	python = { "ruff" },
}

-- 35
vim.pack.add({
	{
		src = "https://github.com/nvim-treesitter/nvim-treesitter-textobjects",
		version = "main",
	},
})

require("nvim-treesitter-textobjects").setup({
	select = {
		lookahead = true,
		selection_modes = {
			["@function.outer"] = "V",
			["@parameter.outer"] = "v",
		},
		include_surrounding_whitespace = false,
	},
	move = {
		set_jumps = true,
	},
})

-- 35
vim.pack.add({
	{
		src = "https://github.com/nvim-mini/mini.splitjoin",
	},
})

local splitjoin = require("mini.splitjoin")

local add_comma = splitjoin.gen_hook.add_trailing_separator()
local del_comma = splitjoin.gen_hook.del_trailing_separator()

splitjoin.setup({
	mappings = {
		toggle = "gS",
		split = "",
		join = "",
	},

	detect = {
		brackets = { "%b()" },
		separator = ",",
	},

	split = {
		hooks_post = {
			function(positions)
				if vim.bo.filetype == "go" then
					return add_comma(positions)
				end

				return positions
			end,
		},
	},

	join = {
		hooks_post = {
			function(positions)
				if vim.bo.filetype == "go" then
					return del_comma(positions)
				end

				return positions
			end,
		},
	},
})

vim.pack.add({
	{
		src = "https://github.com/chrisgrieser/nvim-spider",
	},
})

require("spider").setup({
	skipInsignificantPunctuation = true,
	subwordMovement = true,
	customPatterns = {},
})

-- 36
vim.pack.add({
	{
		src = "https://github.com/jake-stewart/multicursor.nvim",
	},
})

require("multicursor-nvim").setup()

vim.pack.add({
	{
		src = "https://github.com/gbprod/yanky.nvim",
	},
})

-- Yanky
require("yanky").setup({
	ring = {
		history_length = 200,
		storage = "shada",
		sync_with_numbered_registers = true,
		cancel_event = "update",
	},

	system_clipboard = {
		sync_with_ring = true,
	},

	highlight = {
		on_put = true,
		on_yank = true,
		timer = 200,
	},
})

vim.pack.add({
	{
		src = "https://github.com/Wansmer/treesj",
	},
})

require("treesj").setup({
	use_default_keymaps = false,
	max_join_length = 1000,
	check_syntax_error = true,
	cursor_behavior = "hold",
	notify = true,
	dot_repeat = true,
})
