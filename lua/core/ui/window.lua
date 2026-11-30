local M = {}

local theme = require("core.ui.theme")

local Window = {}
Window.__index = Window

local function resolve_size(value, total)
	if value > 0 and value <= 1 then
		return math.floor(total * value)
	end

	return math.floor(value)
end

function M.geometry(options)
	options = options or {}

	local columns = vim.o.columns

	local lines = math.max(
		1,
		vim.o.lines - vim.o.cmdheight - 1
	)

	local width = resolve_size(
		options.width or 0.85,
		columns
	)

	local height = resolve_size(
		options.height or 0.85,
		lines
	)

	width = math.max(
		1,
		math.min(width, columns - 2)
	)

	height = math.max(
		1,
		math.min(height, lines - 2)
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
		and self.win ~= nil
		and self.buf ~= nil
		and vim.api.nvim_win_is_valid(self.win)
		and vim.api.nvim_buf_is_valid(self.buf)
end

function Window:focus()
	if not self:valid() then
		return false
	end

	vim.api.nvim_set_current_win(self.win)

	return true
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

function Window:set_lines(lines)
	if not self:valid() then
		return
	end

	vim.bo[self.buf].modifiable = true

	local ok, err = pcall(
		vim.api.nvim_buf_set_lines,
		self.buf,
		0,
		-1,
		false,
		lines
	)

	vim.bo[self.buf].modifiable = false

	if not ok then
		error(err)
	end
end

function Window:map(key, callback, options)
	if not self:valid() then
		return
	end

	options = vim.tbl_extend("force", {
		silent = true,
		nowait = true,
	}, options or {})

	options.buffer = self.buf

	vim.keymap.set(
		"n",
		key,
		callback,
		options
	)
end

function Window:configure(options)
	if not self:valid() then
		return
	end
    if (options.row ~= nil or options.col ~= nil) and options.relative == nil then
        local current = vim.api.nvim_win_get_config(self.win)
        options = vim.tbl_extend("force", {}, options, { relative = current.relative })
        if current.relative == "win" then options.win = current.win end
    end

	vim.api.nvim_win_set_config(
		self.win,
		options
	)
end

function Window:close()
	if self.closed then
		return
	end

	self.closed = true

	for index = #self.children, 1, -1 do
		self.children[index]:close()
	end

	if self.group then
		pcall(
			vim.api.nvim_del_augroup_by_id,
			self.group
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

	if self.restore_focus
		and self.previous_win
		and vim.api.nvim_win_is_valid(
			self.previous_win
		)
	then
		pcall(
			vim.api.nvim_set_current_win,
			self.previous_win
		)
	end

	if self.on_close then
		self.on_close()
	end
end

function M.open(options)
	options = options or {}

	theme.setup()

	local previous_win =
		vim.api.nvim_get_current_win()

	local geometry

	if options.parent then
		geometry = {
			width = options.width,
			height = options.height,
			row = options.row or 0,
			col = options.col or 0,
		}
	else
		geometry = M.geometry(options)
	end
	local buf = vim.api.nvim_create_buf(
		false,
		true
	)

	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false
	vim.bo[buf].modifiable = false

	vim.bo[buf].filetype =
		options.filetype or "govim-ui"

	local config = {
		relative = options.relative or "editor",

		width = geometry.width,
		height = geometry.height,

		row = options.row or geometry.row,
		col = options.col or geometry.col,

		style = "minimal",
		border = options.border or "rounded",

		focusable = options.focusable ~= false,
		zindex = options.zindex or 50,
	}

	if options.parent then
		config.relative = "win"
		config.win = options.parent.win
		config.anchor = "NW"
		config.row = geometry.row
		config.col = geometry.col
	end

	if options.title then
		config.title = options.title
		config.title_pos = "center"
	end

	if options.footer then
		config.footer = options.footer
		config.footer_pos = "center"
	end

	local ok, win = pcall(
		vim.api.nvim_open_win,
		buf,
		options.enter ~= false,
		config
	)

	if not ok then
		vim.api.nvim_buf_delete(
			buf,
			{ force = true }
		)

		error(win)
	end

	local window = setmetatable({
		win = win,
		buf = buf,

		previous_win = previous_win,

		restore_focus =
			options.restore_focus ~= false,

		children = {},
		closed = false,

		on_close = options.on_close,
	}, Window)

	vim.wo[win].number = false
	vim.wo[win].relativenumber = false
	vim.wo[win].signcolumn = "no"
	vim.wo[win].foldcolumn = "0"
	vim.wo[win].wrap = false
	vim.wo[win].cursorline = false
	vim.wo[win].scrolloff = 0

	vim.wo[win].winhighlight = table.concat({
		"Normal:" .. theme.group("normal"),

		"NormalFloat:"
		.. theme.group("normal"),

		"FloatBorder:"
		.. theme.group("float_border"),

		"FloatTitle:"
		.. theme.group("float_title"),

		"FloatFooter:"
		.. theme.group("footer"),
	}, ",")

	window.group = vim.api.nvim_create_augroup(
		"GoVimUI_Window_" .. buf,
		{ clear = true }
	)

	vim.api.nvim_create_autocmd("WinClosed", {
		group = window.group,

		pattern = tostring(win),

		once = true,

		callback = function()
			vim.schedule(function()
				window:close()
			end)
		end,
	})

    vim.api.nvim_create_autocmd("BufWipeout", {
        group = window.group, buffer = buf, once = true,
        callback = function() vim.schedule(function() window:close() end) end,
    })

	return window
end

function Window:child(options)
	if not self:valid() then
		return nil
	end

	options = vim.tbl_extend("force", {
		border = "none",
		enter = false,
		row = 0,
		col = 0,
		zindex = 51,
		restore_focus = false,
	}, options or {})

	options.parent = self

	local child = M.open(options)

	table.insert(self.children, child)

	return child
end

return M
