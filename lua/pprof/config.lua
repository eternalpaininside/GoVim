local M = {}

local path = vim.fn.stdpath("data")
	.. "/pprof/config.json"

local defaults = {
	benchtime = "5s",
	memprofilerate = 524288,
	mutexprofilefraction = 1,
	blockprofilerate = 1,
	max_profiles = 0,
	retention_days = 0,
	auto_cleanup = false,
}

local fields = {
	{
		key = "benchtime",
		name = "Benchmark duration",
		description = "Examples: 5s, 500ms, 1000x",
		type = "duration",
	},
	{
		key = "memprofilerate",
		name = "Memory profile rate",
		description = "Sampling interval in bytes",
		type = "integer",
		min = 1,
	},
	{
		key = "mutexprofilefraction",
		name = "Mutex profile fraction",
		description = "Sample one in N contention events",
		type = "integer",
		min = 1,
	},
	{
		key = "blockprofilerate",
		name = "Block profile rate",
		description = "Sampling interval in nanoseconds",
		type = "integer",
		min = 1,
	},
	{
		key = "max_profiles",
		name = "Max saved profiles",
		description = "Per project; 0 = unlimited",
		type = "integer",
		min = 0,
	},
	{
		key = "retention_days",
		name = "Retention days",
		description = "0 = unlimited",
		type = "integer",
		min = 0,
	},
	{
		key = "auto_cleanup",
		name = "Automatic cleanup",
		description = "Clean history after profiling",
		type = "boolean",
	},
}

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Pprof Configuration",
	})
end

-- Validation

local function validate(field, value)
	if field.type == "boolean" then
		if type(value) ~= "boolean" then
			return nil
		end

		return value
	end

	if field.type == "integer" then
		local number = tonumber(value)

		if not number
			or number ~= math.floor(number)
			or number < field.min
			or number > 2147483647
		then
			return nil
		end

		return number
	end

	if field.type == "duration" then
		if type(value) ~= "string" then
			return nil
		end

		value = vim.trim(value)

		local count = value:match("^(%d+)x$")

		if count and tonumber(count) > 0 then
			return value
		end

		local number, unit = value:match(
			"^(%d+%.?%d*)(%a+)$"
		)

		local units = {
			ns = true,
			us = true,
			ms = true,
			s = true,
			m = true,
			h = true,
		}

		if number
			and tonumber(number) > 0
			and units[unit]
		then
			return value
		end
	end

	return nil
end

-- Storage

function M.load()
	local config = vim.deepcopy(defaults)

	if vim.fn.filereadable(path) ~= 1 then
		return config
	end

	local ok, saved = pcall(function()
		return vim.json.decode(
			table.concat(
				vim.fn.readfile(path),
				"\n"
			)
		)
	end)

	if not ok or type(saved) ~= "table" then
		notify(
			"Invalid configuration file",
			vim.log.levels.WARN
		)

		return config
	end

	for _, field in ipairs(fields) do
		local value = validate(
			field,
			saved[field.key]
		)

		if value ~= nil then
			config[field.key] = value
		end
	end

	return config
end

function M.save(config)
	vim.fn.mkdir(
		vim.fs.dirname(path),
		"p"
	)

	local ok, result = pcall(
		vim.fn.writefile,
		{ vim.json.encode(config) },
		path
	)

	if not ok or result ~= 0 then
		notify(
			"Cannot save configuration",
			vim.log.levels.ERROR
		)

		return false
	end

	return true
end

function M.reset()
	return M.save(
		vim.deepcopy(defaults)
	)
end

-- Settings UI

local categories = {
	{
		id = "profiling",
		label = "Profiling",
		description =
		"Benchmark execution and memory profiling settings.",

		keys = {
			"benchtime",
			"memprofilerate",
		},
	},

	{
		id = "sampling",
		label = "Sampling",
		description =
		"Mutex contention and blocking event sampling.",

		keys = {
			"mutexprofilefraction",
			"blockprofilerate",
		},
	},

	{
		id = "storage",
		label = "Storage",
		description =
		"Profile history, retention and automatic cleanup.",

		keys = {
			"max_profiles",
			"retention_days",
			"auto_cleanup",
		},
	},
}

local descriptions = {
	benchtime =
	"Benchmark duration or iteration count. Examples: 5s, 500ms, 1000x.",

	memprofilerate =
	"Average memory allocation sampling interval in bytes.",

	mutexprofilefraction =
	"Sample approximately one in N mutex contention events.",

	blockprofilerate =
	"Target sampling interval for blocking events in nanoseconds.",

	max_profiles =
	"Maximum saved profiles per project. Zero means unlimited.",

	retention_days =
	"Profile retention period in days. Zero means unlimited.",

	auto_cleanup =
	"Automatically clean profile history after profiling.",
}

local field_index = {}

for _, field in ipairs(fields) do
	field_index[field.key] = field
end

local category_index = {}

for _, category in ipairs(categories) do
	category_index[category.id] = category
end

-- Schema conversion

local function build_option(key)
	local field = assert(
		field_index[key],
		"Unknown pprof setting: " .. key
	)

	local item = {
		key = key,
		label = field.name,

		description =
			descriptions[key]
			or field.description,
	}

	if field.type == "integer" then
		item.kind = "integer"
		item.min = field.min
		item.max = 2147483647
	elseif field.type == "boolean" then
		item.kind = "boolean"
	elseif field.type == "duration" then
		item.kind = "string"
		item.allow_empty = false

		item.parse = function(input)
			return vim.trim(input)
		end
	end

	item.validate = function(value)
		local validated = validate(
			field,
			value
		)

		if validated == nil then
			return false,
				"Invalid value: " .. field.name
		end

		return true
	end

	return item
end

local function build_categories()
	local result = {}

	for _, category in ipairs(categories) do
		local entry = {
			id = category.id,
			label = category.label,
			description = category.description,
			options = {},
		}

		for _, key in ipairs(category.keys) do
			entry.options[#entry.options + 1] =
				build_option(key)
		end

		result[#result + 1] = entry
	end

	return result
end

-- Convert flat configuration into UI categories.

local function group_values(config)
	local result = {}

	for _, category in ipairs(categories) do
		local entry = {}

		for _, key in ipairs(category.keys) do
			entry[key] = vim.deepcopy(
				config[key]
			)
		end

		result[category.id] = entry
	end

	return result
end

-- Configuration adapter

local function get_values()
	return group_values(M.load())
end

local function get_defaults()
	return group_values(defaults)
end

local function save_values(config)
	local ok = M.save(config)

	if not ok then
		return nil,
			"Cannot save Pprof configuration"
	end

	return true
end

local function set_value(_, key, value)
	local field = field_index[key]

	if not field then
		return nil,
			"Unknown setting: " .. key
	end

	local validated = validate(
		field,
		value
	)

	if validated == nil then
		return nil,
			"Invalid value: " .. field.name
	end

	local config = M.load()

	config[key] = validated

	return save_values(config)
end

local function reset_value(_, key)
	if not field_index[key] then
		return nil,
			"Unknown setting: " .. key
	end

	local config = M.load()

	config[key] = vim.deepcopy(
		defaults[key]
	)

	return save_values(config)
end

local function reset_category(id)
	local category = category_index[id]

	if not category then
		return nil,
			"Unknown category: " .. id
	end

	local config = M.load()

	for _, key in ipairs(category.keys) do
		config[key] = vim.deepcopy(
			defaults[key]
		)
	end

	return save_values(config)
end

local function reset_all()
	return save_values(
		vim.deepcopy(defaults)
	)
end

-- Public API

function M.open()
	local settings = require("core.ui.settings")

	return settings.open({
		title = "Pprof Settings",

		categories = build_categories(),

		defaults = get_defaults(),

		adapter = {
			get = get_values,
			set = set_value,
			reset = reset_value,
			reset_category = reset_category,
			reset_all = reset_all,
		},
	})
end

return M
