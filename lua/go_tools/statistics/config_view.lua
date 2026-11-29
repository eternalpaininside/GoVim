local M = {}

local config = require("go_tools.statistics.config")
local settings = require("core.ui.settings")

local categories = {
	{
		id = "scope",
		label = "Scope",
		description =
		"Control which project files are included in analysis.",

		keys = {
			"include_tests",
			"include_generated",
			"include_vendor",
			"include_hidden",
			"respect_gitignore",
		},
	},

	{
		id = "content",
		label = "Content",
		description =
		"Additional project content and repository statistics.",

		keys = {
			"include_documentation",
			"include_configuration",
			"include_dependencies",
			"include_git",
		},
	},

	{
		id = "performance",
		label = "Performance",
		description =
		"Analysis execution and incremental processing.",

		keys = {
			"incremental",
			"autosave",
			"batch_size",
		},
	},

	{
		id = "history",
		label = "History",
		description =
		"Automatic snapshots and history retention.",

		keys = {
			"auto_save_snapshot",
			"auto_restore_snapshot",
			"max_history",
		},
	},

	{
		id = "appearance",
		label = "Appearance",
		description =
		"Default statistics presentation and sorting.",

		keys = {
			"default_tab",
			"default_sort",
			"descending",
		},
	},

	{
		id = "exclusions",
		label = "Exclusions",
		description =
		"Additional file and directory exclusion rules.",

		keys = {
			"excluded_directories",
			"excluded_extensions",
		},
	},
}

local descriptions = {
	include_tests =
	"Include test files in project statistics.",

	include_generated =
	"Include automatically generated source files.",

	include_vendor =
	"Include vendored dependencies.",

	include_hidden =
	"Include hidden files and directories.",

	respect_gitignore =
	"Respect project Git ignore rules during scanning.",

	include_documentation =
	"Include documentation files in project statistics.",

	include_configuration =
	"Include project configuration files.",

	include_dependencies =
	"Include dependency-related files in analysis.",

	include_git =
	"Include Git repository statistics.",

	incremental =
	"Reuse previous analysis results for unchanged files.",

	autosave =
	"Save modified buffers before project analysis.",

	batch_size =
	"Number of files processed in a single analysis batch.",

	auto_save_snapshot =
	"Automatically save project statistics snapshots.",

	auto_restore_snapshot =
	"Restore previously saved project statistics.",

	max_history =
	"Maximum number of history snapshots. Zero means unlimited.",

	default_tab =
	"Initial tab of the project statistics window.",

	default_sort =
	"Initial sorting criterion for project statistics.",

	descending =
	"Sort statistics in descending order by default.",

	excluded_directories =
	"Additional directories excluded from project analysis.",

	excluded_extensions =
	"Additional file extensions excluded from analysis.",
}

local numeric = {
	batch_size = {
		min = 1,
		max = 1000,
	},

	max_history = {
		min = 0,
	},
}

local schema_index = {}

for _, item in ipairs(config.schema) do
	schema_index[item.key] = item
end

local category_index = {}

for _, category in ipairs(categories) do
	category_index[category.id] = category
end

-- Value conversion

local function to_ui_value(key, value)
	if numeric[key] then
		return tonumber(value)
	end

	return vim.deepcopy(value)
end

local function to_config_value(key, value)
	if numeric[key] then
		return tostring(value)
	end

	return vim.deepcopy(value)
end

-- Schema conversion

local function build_option(key)
	local source = assert(
		schema_index[key],
		"Unknown statistics setting: " .. key
	)

	local item = vim.deepcopy(source)

	item.description = descriptions[key] or ""

	local rule = numeric[key]

	if rule then
		item.kind = "integer"
		item.min = rule.min
		item.max = rule.max
		item.default = tonumber(source.default)
	elseif item.kind == "array" then
		item.element_type = "string"
	end

	item.validate = function(value)
		local valid = config.validate(
			source,
			to_config_value(key, value)
		)

		if not valid then
			return false, "Invalid setting: " .. key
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
			entry[key] = to_ui_value(
				key,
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
	return config.set(
		key,
		to_config_value(key, value)
	)
end

local function reset_value(_, key)
	return config.reset(key)
end

local function reset_category(id)
	local category = category_index[id]

	if not category then
		return nil, "Unknown category: " .. id
	end

	return config.reset_many(
		category.keys
	)
end

-- Public API

function M.open()
	return settings.open({
		title = "Project Statistics Settings",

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
