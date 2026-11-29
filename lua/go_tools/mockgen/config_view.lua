local M = {}

local config = require("go_tools.mockgen.config")
local settings = require("core.ui.settings")

local categories = {
	{
		id = "generation",
		label = "Generation",
		description =
		"Mock generation behavior and interface implementation.",

		keys = {
			"mode",
			"interface_assertions",
			"overwrite",
		},
	},

	{
		id = "output",
		label = "Output",
		description =
		"Generated file locations, names and packages.",

		keys = {
			"directory",
			"suffix",
			"prefix",
			"package",
		},
	},

	{
		id = "editor",
		label = "Editor",
		description =
		"Editor behavior before and after mock generation.",

		keys = {
			"autosave",
			"auto_open",
			"auto_format",
		},
	},

	{
		id = "advanced",
		label = "Advanced",
		description =
		"Additional Mock Generator command-line arguments.",

		keys = {
			"build_flags",
			"extra_args",
		},
	},
}

local descriptions = {
	mode =
	"Default mock generation mode: package or source.",

	interface_assertions =
	"Generate compile-time interface implementation assertions.",

	overwrite =
	"Allow overwriting existing generated mock files.",

	directory =
	"Default destination directory for generated mocks.",

	suffix =
	"Suffix appended to generated mock filenames.",

	prefix =
	"Prefix used for generated mock type names.",

	package =
	"Default package name for generated mock files.",

	autosave =
	"Save modified buffers before generating mocks.",

	auto_open =
	"Automatically open generated mock files.",

	auto_format =
	"Automatically format generated mock source code.",

	build_flags =
	"Additional build flags passed to the generator.",

	extra_args =
	"Additional command-line arguments passed to mockgen.",
}

local schema_index = {}

for _, item in ipairs(config.schema) do
	schema_index[item.key] = item
end

local category_index = {}

for _, category in ipairs(categories) do
	category_index[category.id] = category
end

-- Schema conversion

local function build_option(key)
	local source = assert(
		schema_index[key],
		"Unknown mockgen setting: " .. key
	)

	local item = vim.deepcopy(source)

	item.description = descriptions[key] or ""

	if item.kind == "array" then
		item.element_type = "string"
	elseif item.kind == "string" then
		item.allow_empty = true
	end

	item.validate = function(value)
		local valid = config.validate(
			source,
			value
		)

		if not valid then
			return false,
				"Invalid setting: " .. key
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

local function group_values(values)
	local result = {}

	for _, category in ipairs(categories) do
		local entry = {}

		for _, key in ipairs(category.keys) do
			entry[key] = vim.deepcopy(
				values[key]
			)
		end

		result[category.id] = entry
	end

	return result
end

-- Configuration adapter

local function get_values()
	return group_values(config.get())
end

local function get_defaults()
	return group_values(config.defaults())
end

local function set_value(_, key, value)
	return config.set(key, value)
end

local function reset_value(_, key)
	return config.reset(key)
end

local function reset_category(id)
	local category = category_index[id]

	if not category then
		return nil,
			"Unknown category: " .. id
	end

	return config.reset_many(
		category.keys
	)
end

-- Public API

function M.open()
	return settings.open({
		title = "Mock Generator Settings",

		categories = build_categories(),

		defaults = get_defaults(),

		adapter = {
			get = get_values,
			set = set_value,
			reset = reset_value,
			reset_category = reset_category,
			reset_all = config.reset_all,
		},
	})
end

return M
