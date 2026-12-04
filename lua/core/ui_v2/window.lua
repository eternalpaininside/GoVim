local theme = require("core.ui_v2.theme")

local M = {}
local Window = {}
local hidden_footers = {}

Window.__index = Window

local function resolve_size(value, available)
	if value > 0 and value <= 1 then
		return math.floor(available * value)
	end

	return math.floor(value)
end

function M.geometry(options)
	if type(options.geometry) == "function" then
		return options.geometry()
	end

	if type(options.geometry) == "table" then
		return vim.deepcopy(options.geometry)
	end

	local columns = vim.o.columns

	local lines = math.max(
		1,
		vim.o.lines - vim.o.cmdheight - 1
	)

	local width = math.max(
		1,
		math.min(
			columns - 2,
			resolve_size(options.width or 0.9, columns)
		)
	)

	local height = math.max(
		1,
		math.min(
			lines - 2,
			resolve_size(options.height or 0.85, lines)
		)
	)

	return {
		width = width,
		height = height,
		row = math.max(
			0,
			math.floor((lines - height - 2) / 2)
		),
		col = math.max(
			0,
			math.floor((columns - width - 2) / 2)
		),
	}
end

function Window:valid()
	return not self.closed
		and vim.api.nvim_win_is_valid(self.win)
		and vim.api.nvim_buf_is_valid(self.buf)
		and vim.api.nvim_win_get_buf(self.win)
		== self.buf
end

function Window:size()
	if not self:valid() then
		return nil
	end

	return {
		width = vim.api.nvim_win_get_width(self.win),
		height = vim.api.nvim_win_get_height(self.win),
	}
end

function Window:focus()
	if self:valid() then
		vim.api.nvim_set_current_win(self.win)
	end
end

function Window:cursor()
	if not self:valid() then
		return nil
	end

	return vim.api.nvim_win_get_cursor(self.win)
end

function Window:set_cursor(row, col)
	if not self:valid() then
		return
	end

	local count = vim.api.nvim_buf_line_count(self.buf)

	row = math.max(1, math.min(row, count))

	local line = vim.api.nvim_buf_get_lines(
		self.buf,
		row - 1,
		row,
		false
	)[1] or ""

	col = math.max(0, math.min(col or 0, #line))

	vim.api.nvim_win_set_cursor(
		self.win,
		{ row, col }
	)
end

function Window:set_wrap(enabled)
	if not self:valid() then
		return
	end

	vim.wo[self.win].wrap = enabled

	if enabled then
		vim.api.nvim_win_call(self.win, function()
			local view = vim.fn.winsaveview()

			view.leftcol = 0

			vim.fn.winrestview(view)
		end)
	end
end

function Window:map(key, callback)
	if not self:valid() then
		return
	end

	vim.keymap.set("n", key, callback, {
		buffer = self.buf,
		silent = true,
		nowait = true,
	})
end

function Window:unmap(key)
	if vim.api.nvim_buf_is_valid(self.buf) then
		pcall(vim.keymap.del, "n", key, {
			buffer = self.buf,
		})
	end
end

function Window:resize()
	if not self:valid() then
		return
	end

	if self.options.parent_win
		and not vim.api.nvim_win_is_valid(
			self.options.parent_win
		) then
		self:close()
		return
	end

	local geometry = M.geometry(self.options)

	vim.api.nvim_win_set_config(self.win, {
		relative = self.options.relative
			or "editor",

		win = self.options.parent_win,

		width = geometry.width,
		height = geometry.height,

		row = geometry.row,
		col = geometry.col,
	})
end

function Window:close()
	if self.closed then
		return
	end

	self.closed = true

	if self.augroup then
		pcall(
			vim.api.nvim_del_augroup_by_id,
			self.augroup
		)
	end

	if vim.api.nvim_win_is_valid(self.win) then
		pcall(
			vim.api.nvim_win_close,
			self.win,
			true
		)
	end

	if vim.api.nvim_buf_is_valid(self.buf) then
		pcall(
			vim.api.nvim_buf_delete,
			self.buf,
			{ force = true }
		)
	end

	if self.options.restore_focus ~= false
		and vim.api.nvim_win_is_valid(self.previous_win)
	then
		pcall(
			vim.api.nvim_set_current_win,
			self.previous_win
		)
	end

	if self.options.on_close then
		self.options.on_close(self)
	end
end

function M.footer_hidden(win)
	return hidden_footers[win] ~= nil
end

function M.hide_footer(win)
	if not vim.api.nvim_win_is_valid(win) then
		return nil
	end

	local config = vim.api.nvim_win_get_config(win)

	if config.relative == "" then
		return nil
	end

	if hidden_footers[win] then
		hidden_footers[win].count =
			hidden_footers[win].count + 1

		return win
	end

	local saved = {
		footer = vim.deepcopy(config.footer),
		footer_pos = config.footer_pos or "center",
		count = 1,
	}

	local ok = pcall(
		vim.api.nvim_win_set_config,
		win,
		{ footer = "" }
	)

	if not ok then
		return nil
	end

	hidden_footers[win] = saved

	return win
end

function M.restore_footer(win)
	if not win then
		return
	end

	local saved = hidden_footers[win]

	if not saved then
		return
	end

	saved.count = saved.count - 1

	if saved.count > 0 then
		return
	end

	hidden_footers[win] = nil

	if not vim.api.nvim_win_is_valid(win) then
		return
	end

	vim.api.nvim_win_set_config(win, {
		footer = saved.footer or "",
		footer_pos = saved.footer_pos,
	})
end

function M.set_footer(win, footer)
	local saved = hidden_footers[win]

	if saved then
		saved.footer = footer
		saved.footer_pos = "center"
		return
	end

	if not vim.api.nvim_win_is_valid(win) then
		return
	end

	vim.api.nvim_win_set_config(win, {
		footer = footer or "",
		footer_pos = "center",
	})
end

function M.open(options)
	options = options or {}

	theme.setup()

	local previous_win = vim.api.nvim_get_current_win()
	local geometry = M.geometry(options)

	local buf = vim.api.nvim_create_buf(false, true)

	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false
	vim.bo[buf].modifiable = false
	vim.bo[buf].filetype = options.filetype or "govim-ui-v2"

	local config = {
		relative = options.relative or "editor",
		win = options.parent_win,

		style = "minimal",
		border = options.border or "rounded",

		width = geometry.width,
		height = geometry.height,
		row = geometry.row,
		col = geometry.col,

		focusable = options.focusable ~= false,
		zindex = options.zindex or 50,
	}

	if options.title then
		config.title = " " .. options.title .. " "
		config.title_pos = "center"
	end

	if options.footer then
		config.footer = " " .. options.footer .. " "
		config.footer_pos = "center"
	end

	local ok, win = pcall(
		vim.api.nvim_open_win,
		buf,
		options.enter ~= false,
		config
	)

	if not ok then
		pcall(
			vim.api.nvim_buf_delete,
			buf,
			{ force = true }
		)

		error(win)
	end

	local self = setmetatable({
		win = win,
		buf = buf,

		options = options,
		previous_win = previous_win,

		closed = false,
	}, Window)

	vim.wo[win].number = false
	vim.wo[win].relativenumber = false
	vim.wo[win].signcolumn = "no"
	vim.wo[win].foldcolumn = "0"
	vim.wo[win].wrap = options.wrap ~= false
	vim.wo[win].cursorline = true
	vim.wo[win].scrolloff = 0
	vim.wo[win].winblend = 0
	vim.wo[win].winfixbuf = true

	vim.wo[win].winhighlight = table.concat({
		"Normal:" .. theme.group("normal"),
		"NormalFloat:" .. theme.group("normal"),
		"FloatBorder:" .. theme.group("border"),
		"FloatTitle:" .. theme.group("title"),
		"FloatFooter:" .. theme.group("footer"),
		"CursorLine:" .. theme.group("selected"),
	}, ",")

	self.augroup = vim.api.nvim_create_augroup(
		"GoVimV2_Window_" .. win,
		{ clear = true }
	)

	vim.api.nvim_create_autocmd("WinClosed", {
		group = self.augroup,
		pattern = tostring(win),

		callback = function()
			vim.schedule(function()
				self:close()
			end)
		end,
	})

	if options.auto_resize ~= false then
		vim.api.nvim_create_autocmd("VimResized", {
			group = self.augroup,

			callback = function()
				if self:valid() then
					self:resize()

					if self:valid() and options.on_resize then
						options.on_resize(self)
					end
				end
			end,
		})
	end
	self:map("q", function()
		self:close()
	end)

	self:map("<Esc>", function()
		self:close()
	end)

	for _, key in pairs({
		"<C-o>",
		"<C-i>",
		"<C-^>",
		"<Space>",
	}) do
		self:map(key, function() end)
	end

	return self
end

return M
