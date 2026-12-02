local core = require("core.config")
local settings = require("core.ui_v2.settings")
local adapter = require("core.ui_v2.settings.adapter")

local function validate_duration(value)
	local count = value:match("^(%d+)x$")

	if count then
		return tonumber(count) > 0
	end

	local number, unit =
		value:match("^(%d+%.?%d*)(%a+)$")

	local units = {
		ns = true,
		us = true,
		ms = true,
		s = true,
		m = true,
		h = true,
	}

	return number ~= nil
		and tonumber(number) > 0
		and units[unit] == true
end

local function validate_cpu(value)
	if value == "" then
		return true
	end

	for _, part in ipairs(vim.split(value, ",", {
		plain = true,
	})) do
		if not part:match("^%d+$")
			or tonumber(part) < 1 then
			return false
		end
	end

	return true
end

local schema = {
	{
		key = "benchtime",
		label = "Benchmark duration",
		description = "Duration or iteration count.",
		kind = "string",
		default = "1s",
		allow_empty = false,
		validator = validate_duration,
		parse = vim.trim,
	},
	{
		key = "count",
		label = "Repeat count",
		description = "Number of benchmark repetitions.",
		kind = "integer",
		default = 1,
		min = 1,
		max = 2147483647,
		coerce = true,
	},
	{
		key = "cpu",
		label = "GOMAXPROCS",
		description = "Comma-separated CPU values. Empty means default.",
		kind = "string",
		default = "",
		allow_empty = true,
		validator = validate_cpu,
		parse = function(value)
			return value:gsub("%s+", "")
		end,
	},
	{
		key = "benchmem",
		label = "Memory statistics",
		description = "Report memory usage and allocations.",
		kind = "boolean",
		default = true,
	},
}

local categories = {
	{
		id = "execution",
		label = "Execution",
		description = "Benchmark execution settings.",
		keys = {
			"benchtime",
			"count",
			"cpu",
		},
	},
	{
		id = "memory",
		label = "Memory",
		description = "Memory measurement settings.",
		keys = {
			"benchmem",
		},
	},
}

local config = core.new({
	title = "Benchmark Configuration",

	directory = vim.fs.joinpath(
		vim.fn.stdpath("data"),
		"benchmarks"
	),

	schema = schema,
})

local M = {}

function M.load()
	config.load()
	return config.get()
end

function M.open()
	config.load()

	return settings.open(adapter.flat({
		title = "Benchmark Settings",
		config = config,
		categories = categories,
	}))
end

return M
