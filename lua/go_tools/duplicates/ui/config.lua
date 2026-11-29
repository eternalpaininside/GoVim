local M = {}

local config = require("go_tools.duplicates.config")
local settings = require("core.ui.settings")

local categories = {
	{
		id = "detection",
		label = "Detection",
		description =
		"Duplicate detection algorithms and thresholds.",

		settings = {
			{
				"exact",
				"Exact duplicates",
				"Detect identical token sequences.",
			},
			{
				"structural",
				"Structural duplicates",
				"Detect fragments with equivalent structure.",
			},
			{
				"similar",
				"Similar duplicates",
				"Detect approximately matching fragments.",
			},
			{
				"min_tokens",
				"Minimum tokens",
				"Minimum number of tokens in a duplicate fragment.",
			},
			{
				"min_lines",
				"Minimum lines",
				"Minimum number of lines in a duplicate fragment.",
			},
			{
				"threshold",
				"Similarity threshold",
				"Minimum similarity required to match fragments.",
			},
			{
				"qgram_size",
				"Q-gram size",
				"Number of tokens in a similarity fingerprint.",
			},
			{
				"allow_same_file",
				"Allow same file",
				"Detect duplicates within the same source file.",
			},
			{
				"remove_nested",
				"Remove nested duplicates",
				"Remove duplicate fragments contained in larger matches.",
			},
		},
	},

	{
		id = "normalization",
		label = "Normalization",
		description =
		"Source code normalization and token processing rules.",

		settings = {
			{
				"normalize_identifiers",
				"Normalize identifiers",
				"Normalize variable and function identifiers.",
			},
			{
				"normalize_literals",
				"Normalize literals",
				"Normalize literal values during structural analysis.",
			},
			{
				"ignore_comments",
				"Ignore comments",
				"Exclude comments from duplicate analysis.",
			},
			{
				"preserve_builtin_types",
				"Preserve builtin types",
				"Preserve the names of builtin Go types.",
			},
			{
				"preserve_builtin_functions",
				"Preserve builtin functions",
				"Preserve the names of builtin Go functions.",
			},
		},
	},

	{
		id = "scope",
		label = "Scope",
		description =
		"Control which files and code fragments are analyzed.",

		settings = {
			{
				"ignore_tests",
				"Ignore tests",
				"Exclude Go test files from analysis.",
			},
			{
				"ignore_generated",
				"Ignore generated files",
				"Exclude automatically generated Go source files.",
			},
			{
				"ignore_vendor",
				"Ignore vendor",
				"Exclude vendored dependencies.",
			},
			{
				"ignore_hidden",
				"Ignore hidden files",
				"Exclude hidden files and directories.",
			},
			{
				"include_functions",
				"Include functions",
				"Include function declarations in similarity analysis.",
			},
			{
				"include_methods",
				"Include methods",
				"Include method declarations in similarity analysis.",
			},
			{
				"include_anonymous",
				"Include anonymous functions",
				"Include anonymous functions in similarity analysis.",
			},
			{
				"include_blocks",
				"Include code blocks",
				"Include nested code blocks in similarity analysis.",
			},
			{
				"same_kind_only",
				"Same fragment kind only",
				"Compare similar fragments of the same syntactic kind.",
			},
			{
				"excluded_directories",
				"Excluded directories",
				"Additional directories excluded from scanning.",
			},
			{
				"excluded_files",
				"Excluded files",
				"Additional files excluded from scanning.",
			},
		},
	},

	{
		id = "editor",
		label = "Editor",
		description =
		"Duplicate visualization and editor integration.",

		settings = {
			{
				"lens",
				"Duplicate Lens",
				"Enable inline duplicate information.",
			},
			{
				"clickable_lens",
				"Clickable Lens",
				"Enable interaction with Duplicate Lens.",
			},
			{
				"signs",
				"Gutter signs",
				"Display duplicate indicators in the sign column.",
			},
			{
				"highlight",
				"Highlight duplicates",
				"Highlight duplicated source code fragments.",
			},
			{
				"auto_refresh",
				"Automatic refresh",
				"Automatically refresh duplicate information.",
			},
			{
				"debounce",
				"Refresh debounce",
				"Delay before automatic refresh in milliseconds.",
			},
		},
	},

	{
		id = "storage",
		label = "Storage",
		description =
		"Analysis cache, history and snapshot retention.",

		settings = {
			{
				"cache",
				"Enable cache",
				"Reuse cached file analysis results.",
			},
			{
				"auto_history",
				"Automatic history",
				"Automatically save analysis history when inputs change.",
			},
			{
				"max_snapshots",
				"Maximum snapshots",
				"Maximum number of stored snapshots. Zero means unlimited.",
			},
			{
				"retention_days",
				"Retention days",
				"Snapshot retention period in days. Zero means unlimited.",
			},
		},
	},

	{
		id = "appearance",
		label = "Appearance",
		description =
		"Default presentation and sorting of analysis results.",

		settings = {
			{
				"default_tab",
				"Default tab",
				"Initial tab of the duplicate analysis window.",
			},
			{
				"default_sort",
				"Default sorting",
				"Initial sorting criterion for analysis results.",
			},
			{
				"descending",
				"Descending order",
				"Sort results in descending order by default.",
			},
			{
				"show_similarity",
				"Show similarity",
				"Display similarity information in analysis results.",
			},
		},
	},
}

-- Special value formatting

local function format_percentage(value)
	return string.format(
		"%.6g%%",
		value * 100
	)
end

local function parse_percentage(input)
	local text = vim.trim(input)

	text = text:gsub("%%%s*$", "")

	local value = tonumber(text)

	if value == nil then
		return nil, "Invalid percentage"
	end

	return value / 100
end

-- Schema conversion

local function build_option(
	category,
	definition,
	defaults,
	schema
)
	local key = definition[1]

	local default = defaults[category][key]

	local rule = schema[
	category .. "." .. key
	] or {}

	local item = {
		key = key,
		label = definition[2],
		description = definition[3],

		min = rule.min,
		max = rule.max,
		integer = rule.integer,
	}

	if rule.enum then
		item.kind = "enum"
		item.values = vim.deepcopy(rule.enum)
	elseif type(default) == "boolean" then
		item.kind = "boolean"
	elseif type(default) == "number" then
		item.kind = rule.integer
			and "integer"
			or "number"
	elseif type(default) == "table" then
		item.kind = "array"
		item.element_type = "string"
	else
		item.kind = "string"
	end

	if category == "detection"
		and key == "threshold" then
		item.format = format_percentage
		item.parse = parse_percentage
	end

	item.validate = function(value)
		return config.validate(
			category,
			key,
			value
		)
	end

	return item
end

local function build_categories(defaults, schema)
	local result = {}

	for _, category in ipairs(categories) do
		local entry = {
			id = category.id,
			label = category.label,
			description = category.description,
			options = {},
		}

		for _, definition in ipairs(
			category.settings
		) do
			entry.options[#entry.options + 1] =
				build_option(
					category.id,
					definition,
					defaults,
					schema
				)
		end

		result[#result + 1] = entry
	end

	return result
end

-- Public API

function M.open()
	local defaults = config.defaults()
	local schema = config.schema()

	return settings.open({
		title = "Duplicate Detection Settings",

		categories = build_categories(
			defaults,
			schema
		),

		defaults = defaults,

		adapter = {
			get = config.get,
			set = config.set,
			reset = config.reset,

			reset_category = function(category)
				return config.reset(category)
			end,

			reset_all = config.reset_all,
		},
	})
end

return M
