local Session = {}
Session.__index = Session

function Session.new(args, options)
	options = options or {}

	return setmetatable({
		args = vim.deepcopy(args),
		cwd = options.cwd,

		status = "pending",

		started_at = nil,
		finished_at = nil,

		code = nil,
		signal = nil,
		error = nil,

		streams = {
			stdout = {
				chunks = {},
				lines = {},
				pending = "",
			},
			stderr = {
				chunks = {},
				lines = {},
				pending = "",
			},
		},

		listeners = {},
		process = nil,
		cancel_requested = false,
	}, Session)
end

function Session:elapsed()
	if not self.started_at then
		return 0
	end

	local finish = self.finished_at
		or vim.uv.hrtime()

	return (finish - self.started_at) / 1e9
end

function Session:is_running()
	return self.status == "running"
		or self.status == "stopping"
end

function Session:subscribe(callback)
	local token = {}

	self.listeners[token] = callback

	return function()
		self.listeners[token] = nil
	end
end

function Session:emit(event, data)
	for _, callback in pairs(self.listeners) do
		local ok, err = pcall(
			callback, self, event, data
		)

		if not ok then
			vim.notify(
				tostring(err),
				vim.log.levels.ERROR,
				{ title = "Core Execution" }
			)
		end
	end
end

function Session:append(name, chunk)
	if not chunk or chunk == "" then
		return
	end

	local stream = self.streams[name]

	stream.chunks[#stream.chunks + 1] = chunk

	local text = stream.pending .. chunk
	local offset = 1

	while true do
		local ending = text:find(
			"\n", offset, true
		)

		if not ending then
			break
		end

		local line = text:sub(
			offset, ending - 1
		):gsub("\r$", "")

		stream.lines[#stream.lines + 1] = line

		self:emit("line", {
			stream = name,
			line = line,
		})

		offset = ending + 1
	end

	stream.pending = text:sub(offset)

	self:emit("output", {
		stream = name,
		chunk = chunk,
	})
end

function Session:flush()
	for _, name in ipairs({
		"stdout", "stderr",
	}) do
		local stream = self.streams[name]

		if stream.pending ~= "" then
			local line = stream.pending

			stream.pending = ""
			stream.lines[#stream.lines + 1] = line

			self:emit("line", {
				stream = name,
				line = line,
			})
		end
	end
end

function Session:get_output(name)
	return table.concat(
		self.streams[name or "stdout"].chunks
	)
end

function Session:get_lines(name)
	return vim.deepcopy(
		self.streams[name or "stdout"].lines
	)
end

function Session:finish(result)
	self:flush()

	self.finished_at = vim.uv.hrtime()
	self.code = result.code
	self.signal = result.signal

	if self.cancel_requested then
		self.status = "cancelled"
	elseif result.code == 0
		and (result.signal or 0) == 0
		and not self.error then
		self.status = "completed"
	else
		self.status = "failed"
	end

	self.process = nil

	self:emit("status", self.status)
	self:emit("finish", result)
end

return Session
