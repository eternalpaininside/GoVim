local M = {}

local Events = {}
Events.__index = Events

function M.new(window, on_error)
	return setmetatable({
		window = window,
		handlers = {},
		registered = {},
		on_error = on_error,
	}, Events)
end

function Events:dispatch(key)
	if not self.window:valid() then
		return
	end

	local callback = self.handlers[key]

	if not callback then
		return
	end

	local ok, err = xpcall(
		callback,
		debug.traceback
	)

	if not ok then
		self.on_error(err)
	end
end

function Events:replace(handlers)
	if not self.window:valid() then
		return
	end

	for key in pairs(handlers) do
		if not self.registered[key] then
			local lhs = key

			self.window:map(lhs, function()
				self:dispatch(lhs)
			end)

			self.registered[lhs] = true
		end
	end

	self.handlers = handlers
end

function Events:set(key, callback)
	local handlers = vim.tbl_extend(
		"force",
		{},
		self.handlers
	)

	handlers[key] = callback

	self:replace(handlers)
end

return M
