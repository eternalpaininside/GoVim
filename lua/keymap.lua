local map = vim.keymap.set
local Snacks = require("snacks")

map("n", "<leader>e", function()
	Snacks.explorer({
		layout = {
			preset = "sidebar",
			preview = false,
		},
	})
end, { desc = "Sidebar explorer" })

map("n", "<leader>E", function()
	Snacks.picker.explorer({
		layout = {
			preset = "vertical",
			fullscreen = true,
		},
		auto_close = true,
	})
end, { desc = "Fullscreen explorer" })

map("n", "<leader>fo", vim.lsp.buf.format,
	{ desc = "LSP format" })

map("n", "<leader>h", function()
	Snacks.dashboard()
end, { desc = "Main menu" })

map("n", "<leader>t", function()
	Snacks.terminal.toggle()
end, { desc = "Toggle terminal" })

local function toggle_fullscreen_terminal()
	if vim.bo.buftype == "terminal" and vim.t.fullscreen_terminal then
		vim.cmd("stopinsert")
		vim.cmd("tabclose")
		return
	end

	vim.cmd("tabnew")
	vim.t.fullscreen_terminal = true
	vim.cmd("terminal")
	vim.cmd("startinsert")
end

map({ "n", "t" }, "<leader>T", toggle_fullscreen_terminal, {
	desc = "Toggle fullscreen terminal",
})

map("t", "<Esc>", [[<C-\><C-n>]], {
	desc = "Exit terminal mode",
})

map("n", "<leader>i", function()
	local enabled = vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })
	vim.lsp.inlay_hint.enable(not enabled, { bufnr = 0 })
end, { desc = "Toggle inlay hints" })

map("n", "<Esc>", function()
	local win = vim.api.nvim_get_current_win()

	if vim.api.nvim_win_get_config(win).relative ~= "" then
		vim.api.nvim_win_close(win, true)
	else
		vim.cmd("nohlsearch")
	end
end, { desc = "Close floating window" })

map("n", "<S-l>", "<cmd>BufferLineCycleNext<CR>")
map("n", "<S-h>", "<cmd>BufferLineCyclePrev<CR>")

map("n", "<leader>x", function()
	local buf = vim.api.nvim_get_current_buf()

	if vim.bo[buf].buftype == "terminal" then
		vim.cmd("bdelete!")
	else
		vim.cmd("bdelete")
	end
end, { desc = "Close current buffer" })

map("n", "<Tab>", "<cmd>bnext<CR>",
	{ desc = "Next buffer" })

map("n", "<S-Tab>", "<cmd>bprevious<CR>",
	{ desc = "Previous buffer" })

local function open_dir(path)
	Snacks.picker.explorer({
		cwd = path,
		layout = {
			preset = "vertical",
			fullscreen = true,
		},
		auto_close = true,
	})
end

vim.api.nvim_create_user_command("GoRoot", function(opts)
	local goroot = vim.fn.trim(vim.fn.system("go env GOROOT"))

	if opts.args == "" then
		open_dir(goroot)
		return
	end

	local path = vim.fs.joinpath(goroot, (opts.args:gsub("^/", "")))
	local stat = vim.uv.fs_stat(path)

	if not stat then
		vim.notify("Path not found: " .. path, vim.log.levels.ERROR)
		return
	end

	if stat.type == "directory" then
		open_dir(path)
	else
		vim.cmd.edit(vim.fn.fnameescape(path))
	end
end, { nargs = "?" })
vim.api.nvim_create_user_command("NvimConfig", function()
	open_dir(vim.fn.expand("~/.config/progs"))
end, {})

map("n", "<leader>r", "<cmd>GoRoot<CR>", {
	desc = "Open Go SDK",
})

map("n", "<leader>c", "<cmd>NvimConfig<CR>", {
	desc = "Open Neovim config",
})

map("n", "zR", require("ufo").openAllFolds)
map("n", "zM", require("ufo").closeAllFolds)
map("n", "zp", function()
	require("ufo").peekFoldedLinesUnderCursor()
end, { desc = "Preview folded code" })

-- Outline
map("n", "<leader>o", "<cmd>Outline<CR>",
	{ desc = "File structure" })

-- Git
map("n", "<leader>gg", function()
	Snacks.lazygit()
end, { desc = "LazyGit" })

map("n", "<leader>gd", "<cmd>DiffviewOpen<CR>",
	{ desc = "Git diff" })

map("n", "<leader>gc", "<cmd>DiffviewClose<CR>",
	{ desc = "Close diff" })

map("n", "<leader>gh", "<cmd>DiffviewFileHistory %<CR>",
	{ desc = "File history" })

map("n", "<leader>gp", function()
	require("gitsigns").preview_hunk()
end, { desc = "Preview changes" })

map("n", "<leader>gb", function()
	require("gitsigns").blame_line()
end, { desc = "Git blame" })

map("n", "<leader>gr", function()
	require("gitsigns").reset_hunk()
end, { desc = "reset changes" })

-- Diagnostics
map("n", "<leader>xx", "<cmd>Trouble diagnostics toggle<CR>",
	{ desc = "Project problems" })

map("n", "<leader>xb",
	"<cmd>Trouble diagnostics toggle filter.buf=0<CR>",
	{ desc = "File problems" })

map("n", "<leader>xt", "<cmd>TodoTrouble<CR>",
	{ desc = "TODO comments" })

-- Formatting
map("n", "<leader>vf", function()
	require("conform").format({
		async = true,
		lsp_format = "fallback",
	})
end, { desc = "Format code" })

-- Debugging
map("n", "<F5>", function()
	require("dap").continue()
end, { desc = "Start debugging" })

map("n", "<F9>", function()
	require("dap").toggle_breakpoint()
end, { desc = "Toggle breakpoint" })

map("n", "<F10>", function()
	require("dap").step_over()
end, { desc = "Step over" })

map("n", "<F11>", function()
	require("dap").step_into()
end, { desc = "Step into" })

map("n", "<F12>", function()
	require("dap").step_out()
end, { desc = "Step out" })

map("n", "<leader>du", function()
	require("dapui").toggle()
end, { desc = "Debugger UI" })

map("n", "<leader>dq", function()
	require("dap").terminate()
end, { desc = "Stop debugging" })

-- Tests
map("n", "<leader>tt", function()
	require("neotest").run.run()
end, { desc = "Run nearest test" })

map("n", "<leader>tf", function()
	require("neotest").run.run(vim.fn.expand("%"))
end, { desc = "Run file tests" })

map("n", "<leader>ta", function()
	require("neotest").run.run(vim.fn.getcwd())
end, { desc = "Run project tests" })

map("n", "<leader>ts", function()
	require("neotest").summary.toggle()
end, { desc = "Test summary" })

map("n", "<leader>to", function()
	require("neotest").output.open({ enter = true })
end, { desc = "Test output" })

-- Tasks
map("n", "<leader>rr", "<cmd>OverseerRun<CR>",
	{ desc = "Run task" })

map("n", "<leader>rt", "<cmd>OverseerToggle<CR>",
	{ desc = "Task manager" })

-- Database
map("n", "<leader>db", "<cmd>DBUIToggle<CR>",
	{ desc = "Database explorer" })


-- Search and replace
map("n", "<leader>sr", function()
	require("grug-far").open()
end, { desc = "Search and replace" })

-- Flash
map({ "n", "x", "o" }, "s", function()
	require("flash").jump()
end, { desc = "Flash jump" })

map({ "n", "x", "o" }, "S", function()
	require("flash").treesitter()
end, { desc = "Flash Treesitter" })

-- Refactoring
map({ "n", "x" }, "<leader>vr", function()
	require("refactoring").select_refactor()
end, { desc = "Refactoring" })

-- LSP navigation
map("n", "gd", vim.lsp.buf.definition,
	{ desc = "Go to definition" })

map("n", "gD", vim.lsp.buf.declaration,
	{ desc = "Go to declaration" })

map("n", "gi", vim.lsp.buf.implementation,
	{ desc = "Go to implementation" })

map("n", "gr", vim.lsp.buf.references,
	{ desc = "Find usages" })

map("n", "gy", vim.lsp.buf.type_definition,
	{ desc = "Go to type definition" })

map("n", "K", vim.lsp.buf.hover,
	{ desc = "Documentation" })

map("n", "<leader>rn", vim.lsp.buf.rename,
	{ desc = "Rename symbol" })

map({ "n", "x" }, "<leader>ca", vim.lsp.buf.code_action,
	{ desc = "Code actions" })

map("n", "<leader>ci", vim.lsp.buf.incoming_calls,
	{ desc = "Incoming calls" })

map("n", "<leader>co", vim.lsp.buf.outgoing_calls,
	{ desc = "Outgoing calls" })

map("n", "<leader>cl", vim.lsp.codelens.run,
	{ desc = "Run code lens" })

-- Treesitter Textobjects
local select = require("nvim-treesitter-textobjects.select")
local move = require("nvim-treesitter-textobjects.move")
local swap = require("nvim-treesitter-textobjects.swap")

local objects = {
	["af"] = "@function.outer",
	["if"] = "@function.inner",

	["aa"] = "@parameter.outer",
	["ia"] = "@parameter.inner",

	["al"] = "@loop.outer",
	["il"] = "@loop.inner",

	["ai"] = "@conditional.outer",
	["ii"] = "@conditional.inner",

	["ac"] = "@class.outer",
	["ic"] = "@class.inner",
}

for key, object in pairs(objects) do
	map({ "x", "o" }, key, function()
		select.select_textobject(object, "textobjects")
	end, { desc = object })
end

-- Navigation
local movements = {
	f = "@function.outer",
	a = "@parameter.outer",
	l = "@loop.outer",
	i = "@conditional.outer",
	c = "@class.outer",
}

for key, object in pairs(movements) do
	map({ "n", "x", "o" }, "]" .. key, function()
		move.goto_next_start(object, "textobjects")
	end, { desc = "Next " .. object })

	map({ "n", "x", "o" }, "[" .. key, function()
		move.goto_previous_start(object, "textobjects")
	end, { desc = "Previous " .. object })
end

-- Swap parameters
map("n", "<leader>sn", function()
	swap.swap_next("@parameter.inner")
end, { desc = "Swap with next parameter" })

map("n", "<leader>sp", function()
	swap.swap_previous("@parameter.inner")
end, { desc = "Swap with previous parameter" })

-- Nvim Spider
for _, motion in ipairs({ "w", "e", "b", "ge" }) do
	map({ "n", "o", "x" }, motion, function()
		require("spider").motion(motion)
	end, {
		desc = "Spider" .. motion,
	})
end

-- Multicursor
local mc = require("multicursor-nvim")

-- Add cursors
map({ "n", "x" }, "<leader>mk", function()
	mc.lineAddCursor(-1)
end, { desc = "Add cursor above" })

map({ "n", "x" }, "<leader>mj", function()
	mc.lineAddCursor(1)
end, { desc = "Add cursor below" })

-- Select matches
map({ "n", "x" }, "<leader>mn", function()
	mc.matchAddCursor(1)
end, { desc = "Add next match" })

map({ "n", "x" }, "<leader>mp", function()
	mc.matchAddCursor(-1)
end, { desc = "Add previous match" })

map({ "n", "x" }, "<leader>ms", function()
	mc.matchSkipCursor(1)
end, { desc = "Skip next match" })

map({ "n", "x" }, "<leader>ma", function()
	mc.matchAllAddCursors()
end, { desc = "Add all matches" })

-- Navigate between cursors
map({ "n", "x" }, "<leader>mh", mc.prevCursor, {
	desc = "Previous cursor",
})

map({ "n", "x" }, "<leader>ml", mc.nextCursor, {
	desc = "Next cursor",
})

-- Delete cursor
map({ "n", "x" }, "<leader>md", mc.deleteCursor, {
	desc = "Delete cursor",
})

-- Clear all cursors
map("n", "<leader>mq", function()
	mc.clearCursors()
end, { desc = "Clear all cursors" })

-- Yanky
map({ "n", "x" }, "y", "<Plug>(YankyYank)", {
	desc = "Yank text",
})

map({ "n", "x" }, "p", "<Plug>(YankyPutAfter)", {
	desc = "Paste after",
})

map({ "n", "x" }, "P", "<Plug>(YankyPutBefore)", {
	desc = "Paste before",
})

map("n", "<leader>yp", "<Plug>(YankyCycleForward)", {
	desc = "Next yank",
})

map("n", "<leader>yn", "<Plug>(YankyCycleBackward)", {
	desc = "Previous yank",
})

map("n", "<leader>yh", function()
	require("fzf-lua").registers()
end, { desc = "Registers history" })

-- Go Usages
map("n", "<leader>ur", function()
	require("go_tools.usages").refresh()
end, { desc = "Refresh usages" })

map("n", "<leader>uc", function()
	require("go_tools.usages").clear()
end, { desc = "Clear usages" })

-- Generate Go constructor
map("n", "<leader>gn", function()
	require("go_tools.constructor").generate()
end, { desc = "Generate Go constructor" })

-- Generate interface implementation
map("n", "<leader>gi", function()
	require("go_tools.implementation").generate()
end, { desc = "Implement Go interface" })

-- Generate test for current function
map("n", "<leader>gt", function()
	require("go_tools.gotests").generate()
end, { desc = "Generate Go test" })

-- Generate tests for entire file
map("n", "<leader>gT", function()
	require("go_tools.gotests").generate_all()
end, { desc = "Generate all Go tests" })

-- Switch between source and test
map("n", "<leader>gs", function()
	require("go_tools.gotests").toggle()
end, { desc = "Toggle Go test file" })

-- Run benchmark under cursor
map("n", "<leader>br", function()
	require("benchmark").run()
end, { desc = "Run benchmark" })

-- Run all package benchmarks
map("n", "<leader>ba", function()
	require("benchmark").run_all()
end, { desc = "Run all benchmarks" })

map("n", "<leader>bg", function()
	require("benchmark").generate()
end, { desc = "Generate Go benchmark" })

map("n", "<leader>bc", function()
	require("benchmark").configure()
end, { desc = "Benchmark configuration" })

-- Benchmark comparison
map("n", "<leader>bs", function()
	require("benchmark.benchstat").save()
end, { desc = "Save benchmark result" })

map("n", "<leader>bd", function()
	require("benchmark.benchstat").compare()
end, { desc = "Compare benchmark results" })

map("n", "<leader>bh", function()
	require("benchmark.benchstat").history()
end, { desc = "Benchmark history" })

map("n", "<leader>bD", function()
	require("benchmark.benchstat").delete()
end, { desc = "Delete benchmark result" })

map("n", "<leader>bp", function()
	require("pprof").open()
end, {
	desc = "Profile benchmark"
})

map("n", "<leader>bH", function()
	require("pprof.history").open()
end, {
	desc = "Pprof history",
})

map("n", "<leader>bx", function()
	require("pprof.history").delete()
end, {
	desc = "Delete profile",
})

map("n", "<leader>bX", function()
	require("pprof.history").delete_all()
end, {
	desc = "Delete all project profiles",
})

map("n", "<leader>bB", function()
	require("pprof.source").back()
end, {
	desc = "Back to source profile",
})

map("n", "<leader>bP", function()
	require("pprof.config").open()
end, {
	desc = "Pprof configuration",
})

map("n", "gS", function()
	require("treesj").split()
end, { desc = "Split syntax node" })

map("n", "gJ", function()
	require("treesj").join()
end, { desc = "Join syntax node" })

map("n", "gM", function()
	require("treesj").toggle()
end, { desc = "Toggle syntax node" })

-- Navigate between Git changes
map("n", "]g", function()
	require("gitsigns").nav_hunk("next")
end, { desc = "Next Git change" })

map("n", "[g", function()
	require("gitsigns").nav_hunk("prev")
end, { desc = "Previous Git change" })

-- Go Coverage
map("n", "<leader>vc", function()
	require("coverage").run_project()
end, { desc = "Run project coverage" })

map("n", "<leader>vp", function()
	require("coverage").run_package()
end, { desc = "Run package coverage" })

map("n", "<leader>vs", function()
	require("coverage").summary()
end, { desc = "Coverage statistics" })

map("n", "<leader>vv", function()
	require("coverage").toggle()
end, { desc = "Toggle coverage highlighting" })

map("n", "<leader>vm", function()
	require("coverage").select_mode()
end, { desc = "Coverage display mode" })

map("n", "<leader>vx", function()
	require("coverage").clear()
end, { desc = "Clear coverage" })

map("n", "<leader>vh", function()
	require("coverage").open_history()
end, { desc = "Coverage History" })

map("n", "<leader>vS", function()
	require("coverage").save_snapshot()
end, { desc = "Save Coverage Snapshot" })

map("n", "<leader>vl", function()
	require("coverage").restore_latest()
end, { desc = "Restore Latest Coverage" })

map("n", "<leader>vb", function()
	require("coverage").compare()
end, { desc = "Compare Coverage Snapshots" })

map("n", "<leader>vC", function()
	require("coverage.config_view").open()
end, {
	desc = "Coverage settings",
})

-- Coverage navigation

map("n", "]u", function()
	require("coverage.navigation").next()
end, { desc = "Next uncovered block" })

map("n", "[u", function()
	require("coverage.navigation").previous()
end, { desc = "Previous uncovered block" })

map("n", "]U", function()
	require("coverage.navigation").next_project()
end, { desc = "Next project uncovered block" })

map("n", "[U", function()
	require("coverage.navigation").previous_project()
end, { desc = "Previous project uncovered block" })

-- Go Mock Generator

map("n", "<leader>gm", function()
	require("go_tools.mockgen").generate()
end, {
	desc = "Generate Go mock",
})

map("n", "<leader>gM", function()
	require("go_tools.mockgen").select()
end, {
	desc = "Select interfaces for mock generation",
})

map("n", "<leader>gR", function()
	require("go_tools.mockgen").regenerate()
end, {
	desc = "Regenerate Go mock",
})

map("n", "<leader>gC", function()
	require("go_tools.mockgen").configure()
end, {
	desc = "Mock Generator settings",
})

-- Project Statistics

local statistics = "go_tools.statistics"

map("n", "<leader>ps", function()
	require(statistics).open()
end, { desc = "Project statistics" })

map("n", "<leader>pr", function()
	require(statistics).refresh()
end, { desc = "Refresh project statistics" })

map("n", "<leader>ph", function()
	require(statistics).open_history()
end, { desc = "Project statistics history" })

map("n", "<leader>pc", function()
	require(statistics).compare()
end, { desc = "Compare statistics snapshots" })

map("n", "<leader>pS", function()
	require(statistics).save_snapshot()
end, { desc = "Save statistics snapshot" })

map("n", "<leader>pe", function()
	require(statistics).export()
end, { desc = "Export project statistics" })

map("n", "<leader>pC", function()
	require(statistics).configure()
end, { desc = "Project statistics settings" })

-- Duplicate Statistics
map("n", "<leader>dd", function()
	require("go_tools.duplicates").open()
end, { desc = "Duplicate Detection" })

vim.api.nvim_create_user_command(
	"DuplicateCancel",
	function()
		require("go_tools.duplicates").cancel()
	end,
	{}
)
