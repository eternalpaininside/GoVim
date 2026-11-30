local window = require("core.ui.window")
local functional = require("core.ui.functional")
local renderer = require("core.ui.renderer")
local events = require("core.ui.events")

local M = {}
local Screen = {}

Screen.__index = Screen

function Screen:valid()
	return not self.closed
		and self.window:valid()
end

function Screen:get(key)
	if key == nil then
		return self.state
	end

	return self.state[key]
end

function Screen:set(key, value)
	if not self:valid() then
		return
	end

	self.state[key] = value
	self:render()
end

function Screen:update(values)
	if not self:valid() then
		return
	end

	for key, value in pairs(values) do
		self.state[key] = value
	end

	self:render()
end

function Screen:selected_id()
	return functional.selected(
		self.window,
		self.document,
		"ids"
	)
end

function Screen:selected_action()
	return functional.selected(
		self.window,
		self.document,
		"actions"
	)
end

function Screen:activate()
	local action = self:selected_action()

	if type(action) == "function" then
		action(self)
	end
end

function Screen:save_view()
	if not self:valid() then
		return nil
	end

	return vim.api.nvim_win_call(
		self.window.win,
		function()
			return vim.fn.winsaveview()
		end
	)
end

function Screen:restore_view(view)
	if not view or not self:valid() then
		return
	end

	local cursor = vim.api.nvim_win_get_cursor(
		self.window.win
	)

	local size = self.window:size()
	local count = vim.api.nvim_buf_line_count(
		self.window.buf
	)

	view = vim.deepcopy(view)

	view.lnum = cursor[1]
	view.col = cursor[2]

	view.topline = math.max(
		1,
		math.min(
			view.topline,
			math.max(1, count - size.height + 1)
		)
	)

	if cursor[1] < view.topline then
		view.topline = cursor[1]
	elseif cursor[1] >= view.topline + size.height then
		view.topline = cursor[1] - size.height + 1
	end

	vim.api.nvim_win_call(
		self.window.win,
		function()
			vim.fn.winrestview(view)
		end
	)
end

function Screen:select(id)
	if not self:valid() or not self.document then
		return false
	end

	if id == nil then
		return false
	end

	for row, value in pairs(self.document.ids) do
		if value == id then
			vim.api.nvim_win_set_cursor(
				self.window.win,
				{ row, 0 }
			)

			return true
		end
	end

	return false
end

function Screen:select_first()
	if not self:valid() or not self.document then
		return false
	end

	local first

	for row in pairs(self.document.ids) do
		if not first or row < first then
			first = row
		end
	end

	for row in pairs(self.document.actions) do
		if not first or row < first then
			first = row
		end
	end

	if not first then
		return false
	end

	vim.api.nvim_win_set_cursor(
		self.window.win,
		{ first, 0 }
	)

	return true
end

function Screen:render()
	if not self:valid() or self.rendering then
		return
	end

	self.rendering = true

	local ok, err = xpcall(function()
		local initial = self.document == nil
		local selected = self:selected_id()
		local view = self:save_view()
		local size = self.window:size()

		local document = functional.new(
			math.max(1, size.width - 2)
		)

		renderer.render(
			document,
			self.options.components,
			self
		)

		functional.render(
			self.window,
			document,
			selected
		)

		self.document = document
		self:bind()

		if initial and self.options.select_first ~= false then
			self:select_first()
		elseif not initial then
			self:restore_view(view)
		end
	end, debug.traceback)

	self.rendering = false

	if not ok then
		error(err, 0)
	end
end

function Screen:map(key, callback)
	local handler = function()
		if self:valid() then
			callback(self)
		end
	end

	if self.pending_handlers then
		self.pending_handlers[key] = handler
	else
		self.events:set(key, handler)
	end
end

function Screen:bind()
	self.pending_handlers = {}

	local ok, err = xpcall(function()
		self:map("q", function(screen)
			screen:close()
		end)

		self:map("<Esc>", function(screen)
			screen:close()
		end)

		self:map("<CR>", function(screen)
			screen:activate()
		end)

		renderer.bind(
			self.options.components,
			self
		)

		for key, callback in pairs(
			self.options.actions or {}
		) do
			self:map(key, callback)
		end
	end, debug.traceback)

	local handlers = self.pending_handlers

	self.pending_handlers = nil

	if not ok then
		error(err, 0)
	end

	self.events:replace(handlers)
end

function Screen:resize()
	if not self:valid() then
		return
	end

	local geometry = window.geometry({
		width = self.options.width or 0.94,
		height = self.options.height or 0.90,
	})

	self.window:configure(geometry)
	self:render()
end

function Screen:bind_events()
	self.group = vim.api.nvim_create_augroup(
		"GoVimUI_Screen_" .. self.window.buf,
		{ clear = true }
	)

	vim.api.nvim_create_autocmd("VimResized", {
		group = self.group,

		callback = function()
			vim.schedule(function()
				if not self:valid() then
					return
				end

				local ok, err = xpcall(function()
					self:resize()
				end, debug.traceback)

				if not ok then
					vim.notify(
						err,
						vim.log.levels.ERROR,
						{ title = "GoVim UI" }
					)
				end
			end)
		end,
	})
end

function Screen:cleanup()
	if self.closed then
		return
	end

	self.closed = true

	if self.group then
		pcall(
			vim.api.nvim_del_augroup_by_id,
			self.group
		)

		self.group = nil
	end

	if self.options.on_close then
		self.options.on_close(self)
	end
end

function Screen:close()
	if self.closed then
		return
	end

	self.window:close()
end

function M.open(options)
	assert(type(options) == "table")
	assert(
		type(options.components) == "table"
		or type(options.components) == "function"
	)

	functional.setup()

	local self = setmetatable({
		options = options,
		state = vim.deepcopy(options.state or {}),
		document = nil,
		closed = false,
		rendering = false,
	}, Screen)

	self.window = window.open({
		title = options.title or "GoVim",
		filetype = options.filetype or "govim-ui",
		width = options.width or 0.94,
		height = options.height or 0.90,
		border = options.border or "rounded",

		on_close = function()
			self:cleanup()
		end,
	})

	local ok, err = xpcall(function()
		self.events = events.new(
			self.window,
			function(message)
				vim.notify(
					message,
					vim.log.levels.ERROR,
					{
						title = self.options.title
							or "GoVim UI",
					}
				)
			end
		)

		vim.wo[self.window.win].cursorline = true

		self:render()
		self:bind_events()
	end, debug.traceback)

	if not ok then
		self:close()
		error(err, 0)
	end

	return self
end

return M
