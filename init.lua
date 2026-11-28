vim.g.start_time = vim.fn.reltime()

require("config")
require("plugins")
require("keymap")
require("lsp")
require("autocmd")
require("go_tools.usages")

vim.cmd.colorscheme "tokyonight-night"
