local core = require("core.config")
local storage = require("core.config.storage")
local settings = require("core.ui_v2.settings")
local adapter = require("core.ui_v2.settings.adapter")

local units = {
	ns = true,
	us = true,
	ms = true,
	s = true,
	m = true,
	h = true,
}

local function validate_duration(value)
	if type(value) ~= "string" then
		return false
	end

	value = vim.trim(value)

	local count = value:match("^(%d+)x$")

	if count then
		return tonumber(count) > 0
	end

	local number, unit =
		value:match("^(%d+%.?%d*)(%a+)$")

	return number ~= nil
		and tonumber(number) > 0
		and units[unit] == true
end

local schema = {
	{
		key = "benchtime",
		label = "Benchmark duration",
		description = "Benchmark duration or iteration count. Examples: 5s, 500ms, 1000x.",
		kind = "string",
		default = "5s",
		allow_empty = false,
		validator = validate_duration,
		parse = vim.trim,
	},
	{
		key = "memprofilerate",
		label = "Memory profile rate",
		description = "Average memory allocation sampling interval in bytes.",
		kind = "integer",
		default = 524288,
		min = 1,
	},
	{
		key = "mutexprofilefraction",
		label = "Mutex profile fraction",
		description = "Sample approximately one in N mutex contention events.",
		kind = "integer",
		default = 1,
		min = 1,
	},
	{
		key = "blockprofilerate",
		label = "Block profile rate",
		description = "Target sampling interval for blocking events in nanoseconds.",
		kind = "integer",
		default = 1,
		min = 1,
	},
	{
		key = "max_profiles",
		label = "Max saved profiles",
		description = "Maximum saved profiles per project. Zero means unlimited.",
		kind = "integer",
		default = 0,
		min = 0,
	},
	{
		key = "retention_days",
		label = "Retention days",
		description = "Profile retention period in days. Zero means unlimited.",
		kind = "integer",
		default = 0,
		min = 0,
	},
	{
		key = "auto_cleanup",
		label = "Automatic cleanup",
		description = "Automatically clean profile history after profiling.",
		kind = "boolean",
		default = false,
	},
}

for _, item in ipairs(schema) do
	if item.kind == "integer" then
		item.max = 2147483647
		item.coerce = true
	end
end

local categories = {
	{
		id = "profiling",
		label = "Profiling",
		description = "Benchmark execution and memory profiling settings.",
		keys = {
			"benchtime",
			"memprofilerate",
		},
	},
	{
		id = "sampling",
		label = "Sampling",
		description = "Mutex contention and blocking event sampling.",
		keys = {
			"mutexprofilefraction",
			"blockprofilerate",
		},
	},
	{
		id = "storage",
		label = "Storage",
		description = "Profile history, retention and automatic cleanup.",
		keys = {
			"max_profiles",
			"retention_days",
			"auto_cleanup",
		},
	},
}

local config = core.new({
	title = "Pprof Configuration",

	directory = vim.fs.joinpath(
		vim.fn.stdpath("data"),
		"pprof"
	),

	schema = schema,
})

local M = {}

-- Preserve the existing Pprof API.

function M.load()
	local values = config.defaults()
	local path = config.get_path()

	if not storage.exists(path) then
		return values
	end

	local saved, err = storage.read(path)

	if not saved then
		vim.notify(err, vim.log.levels.WARN, {
			title = "Pprof Configuration",
		})

		return values
	end

	for _, item in ipairs(schema) do
		local value = saved[item.key]

		if config.validate(item, value) then
			if item.kind == "integer" then
				value = tonumber(value)
			elseif item.key == "benchtime" then
				value = vim.trim(value)
			end

			values[item.key] = value
		end
	end

	return values
end

function M.save(values)
	local ok, err = storage.write(
		config.get_path(),
		values
	)

	if not ok then
		vim.notify(err, vim.log.levels.ERROR, {
			title = "Pprof Configuration",
		})

		return false
	end

	config.load()

	return true
end

function M.reset()
	return M.save(config.defaults())
end

function M.open()
	config.load()

	return settings.open(adapter.flat({
		title = "Pprof Settings",
		config = config,
		categories = categories,
		allow_empty = false,
	}))
end

return M
