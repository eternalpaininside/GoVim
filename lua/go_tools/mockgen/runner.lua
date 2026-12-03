local M = {}

local generator = require("go_tools.mockgen.generator")
local validator = require("go_tools.mockgen.validator")

local Runner = {}
Runner.__index = Runner

function M.new(tasks, on_change)
	local self = setmetatable({
		tasks = vim.deepcopy(tasks),
		status = "idle",

		current = 0,
		completed = 0,
		failed = 0,
		skipped = 0,
		blocked = 0,

		started_at = nil,
		finished_at = nil,
		validation = nil,

		stop_requested = false,
		on_change = on_change,
	}, Runner)

	for _, task in ipairs(self.tasks) do
		task.status = "pending"
		task.error = nil
		task.destination = nil
		task.started_at = nil
		task.finished_at = nil
	end

	return self
end

function Runner:emit()
	if self.on_change then
		self.on_change(self)
	end
end

function Runner:is_running()
	return self.status == "running"
end

function Runner:duration()
	if not self.started_at then
		return 0
	end

	return (
		(self.finished_at or vim.uv.hrtime())
		- self.started_at
	) / 1e9
end

function Runner:progress()
	if #self.tasks == 0 then
		return 0
	end

	return (
		self.completed
		+ self.failed
		+ self.skipped
		+ self.blocked
	) / #self.tasks
end

function Runner:finish()
	self.finished_at = vim.uv.hrtime()

	if self.stop_requested then
		self.status = "cancelled"
	elseif self.blocked == #self.tasks then
		self.status = "blocked"
	elseif self.failed == 0 and self.blocked == 0 then
		self.status = "completed"
	elseif self.completed == 0 then
		self.status = "failed"
	else
		self.status = "partial"
	end

	self:emit()
end

function Runner:next()
	if self.stop_requested then
		for _, task in ipairs(self.tasks) do
			if task.status == "pending" then
				task.status = "skipped"
				self.skipped = self.skipped + 1
			end
		end

		self:finish()
		return
	end

	repeat
		self.current = self.current + 1
	until not self.tasks[self.current]
		or self.tasks[self.current].status == "pending"

	local task = self.tasks[self.current]
	if not task then
		self:finish()
		return
	end

	task.status = "running"
	task.started_at = vim.uv.hrtime()

	self:emit()

	local finished = false

	local function complete(destination, err)
		if finished then
			return
		end

		finished = true
		task.finished_at = vim.uv.hrtime()

		if destination then
			task.status = "completed"
			task.destination = destination

			self.completed = self.completed + 1
		else
			task.status = "failed"
			task.error = err or "Generation failed"

			self.failed = self.failed + 1
		end

		self:emit()

		vim.schedule(function()
			self:next()
		end)
	end

	local ok, err = pcall(
		generator.generate,
		task.options,
		complete
	)

	if not ok then
		complete(nil, tostring(err))
	end
end

function Runner:start()
	if self.status ~= "idle" then
		return false
	end

	self.validation = validator.validate(self.tasks)

	for _, task in ipairs(self.tasks) do
		local diagnostics =
			self.validation.by_task[task.id] or {}

		task.diagnostics = diagnostics

		for _, diagnostic in ipairs(diagnostics) do
			if diagnostic.severity == "error" then
				task.status = "blocked"

				self.blocked = self.blocked + 1

				break
			end
		end
	end

	if #self.tasks == 0
		or self.blocked == #self.tasks then
		self.status = "blocked"
		self:emit()

		return false
	end

	self.status = "running"
	self.started_at = vim.uv.hrtime()

	self:emit()
	self:next()

	return true
end

function Runner:stop()
	if not self:is_running() then
		return false
	end

	self.stop_requested = true

	self:emit()

	return true
end

return M
