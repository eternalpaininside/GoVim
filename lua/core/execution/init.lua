local Session = require("core.execution.session")
local process = require("core.execution.process")

local M = {}

function M.new(args, options)
	return Session.new(args, options)
end

function M.start(session, options)
	return process.start(session, options)
end

function M.stop(session)
	return process.stop(session)
end

function M.run(args, options)
	options = options or {}

	local session = M.new(args, options)

	if options.on_event then
		session:subscribe(options.on_event)
	end

	M.start(session, options)

	return session
end

return M
