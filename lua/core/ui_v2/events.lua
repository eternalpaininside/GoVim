local M = {}

local Events = {}
Events.__index = Events

function M.new(screen)
	return setmetatable({
		screen = screen,
		registered = {},
		defaults = {},
		actions = {},
	}, Events)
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

return M
