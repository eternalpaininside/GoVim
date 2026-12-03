local M = {}

local Events = {}
Events.__index = Events

function M.new(screen)
	return setmetatable({
		screen = screen,

		registered = {},
		defaults = {},
		actions = {},

		listeners = {},
		last_cursor = nil,
		augroup = nil,
	}, Events)
end

function Events:on(name, callback)
	assert(
		type(callback) == "function",
		"Event callback must be a function"
	)

	self.listeners[name] =
		self.listeners[name] or {}

	local listeners = self.listeners[name]

	listeners[#listeners + 1] = callback

	return function()
		for index, listener in ipairs(listeners) do
			if listener == callback then
				table.remove(listeners, index)
				break
			end
		end
	end
end

function Events:emit(name, ...)
	local listeners = self.listeners[name]

	if not listeners then
		return
	end

	for _, callback in ipairs(vim.list_extend(
		{}, listeners
	)) do
		local ok, err = pcall(callback, ...)

		if not ok then
			vim.notify(
				tostring(err),
				vim.log.levels.ERROR,
				{ title = "GoVim UI" }
			)
		end
	end
end

function Events:register(key)
	if self.registered[key] then
		return
	end

	self.screen.window:map(key, function()
		self:dispatch(key)
	end)

	self.registered[key] = true
end

function Events:set_default(key, callback)
	self.defaults[key] = callback
	self:register(key)
end

function Events:set_action(key, callback)
	self.actions[key] = callback
	self:register(key)
end

function Events:sync(document)
	for _, row in pairs(document.rows) do
		local component = row.component

		if component then
			for key in pairs(component.actions or {}) do
				self:register(key)
			end
		end
	end
end

function Events:dispatch(key)
	local screen = self.screen

	if not screen:valid() then
		return
	end

	local row = screen:selected()
	local component = row and row.component

	local component_action = component
		and component.actions
		and component.actions[key]

	local ok, err = xpcall(function()
		if key == "q" or key == "<Esc>" then
			screen:close()
			return
		end

		if component_action then
			component_action(row.data, screen, row)
		elseif self.actions[key] then
			local handled = self.actions[key](screen)

			if handled ~= false then
				return
			end

			if self.defaults[key] then
				self.defaults[key](screen)
			end
		elseif self.defaults[key] then
			self.defaults[key](screen)
		end
	end, debug.traceback)

	if not ok then
		vim.notify(
			err,
			vim.log.levels.ERROR,
			{ title = "GoVim UI" }
		)
	end
end

function Events:cursor_changed()
	local screen = self.screen

	if not screen:valid()
		or screen.rendering then
		return
	end

	local cursor = screen.window:cursor()
	local row = screen:selected()

	local previous = self.last_cursor

	if previous
		and previous.line == cursor[1]
		and previous.id == (row and row.id) then
		return
	end

	self.last_cursor = {
		line = cursor[1],
		id = row and row.id,
	}

	self:emit(
		"cursor_change",
		row,
		screen
	)
end

function Events:attach()
	local screen = self.screen

	self.augroup =
		vim.api.nvim_create_augroup(
			"GoVimV2_Events_" .. screen.window.buf,
			{ clear = true }
		)

	vim.api.nvim_create_autocmd("CursorMoved", {
		group = self.augroup,
		buffer = screen.window.buf,

		callback = function()
			self:cursor_changed()
		end,
	})
end

function Events:close()
	if self.augroup then
		pcall(
			vim.api.nvim_del_augroup_by_id,
			self.augroup
		)

		self.augroup = nil
	end

	self.listeners = {}
	self.last_cursor = nil
end

return M
