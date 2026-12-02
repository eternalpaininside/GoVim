local M = {}

function M.start(session, options)
	options = options or {}

	if session.status ~= "pending" then
		return false, "Session already started"
	end

	session.started_at = vim.uv.hrtime()
	session.status = "running"

	local function on_output(name)
		return function(err, data)
			vim.schedule(function()
				if err then
					session.error = tostring(err)

					session:emit("error", {
						stream = name,
						message = session.error,
					})
				end

				if data then
					session:append(name, data)
				end
			end)
		end
	end

	local ok, process = pcall(
		vim.system,
		session.args,
		{
			cwd = session.cwd,
			env = options.env,

			text = true,
			detach = true,

			stdout = on_output("stdout"),
			stderr = on_output("stderr"),
		},
		function(result)
			vim.schedule(function()
				session:finish(result)
			end)
		end
	)

	if not ok then
		session.error = tostring(process)

		session:emit("error", {
			message = session.error,
		})

		session:finish({
			code = -1,
			signal = 0,
		})

		return false, session.error
	end

	session.process = process

	session:emit("status", session.status)

	return true
end

function M.stop(session)
	if session.status ~= "running"
		or not session.process then
		return false
	end

	local pid = session.process.pid

	local ok, result, err = pcall(
		vim.uv.kill,
		-pid,
		15
	)

	if not ok then
		return false, tostring(result)
	end

	if result == nil then
		return false, tostring(err)
	end

	session.cancel_requested = true
	session.status = "stopping"

	session:emit("status", session.status)

	return true
end

return M
