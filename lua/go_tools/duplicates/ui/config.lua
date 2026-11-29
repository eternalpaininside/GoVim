local M = {}

local config = require("go_tools.duplicates.config")
local view = require("go_tools.mockgen.view")

local categories = {
	{
		id = "detection",
		label = "Detection",
		settings = {
			{ "exact", "Exact duplicates",
				"Detect identical token sequences." },

			{ "structural", "Structural duplicates",
				"Detect fragments with equivalent structure." },

			{ "similar", "Similar duplicates",
				"Detect approximately matching fragments." },

			{ "min_tokens", "Minimum tokens",
				"Minimum number of tokens in a fragment." },

			{ "min_lines", "Minimum lines",
				"Minimum number of lines in a fragment." },

			{ "threshold", "Similarity threshold",
				"Minimum similarity required for a match." },

			{ "qgram_size", "Q-gram size",
				"Token sequence size used by similarity filters." },

			{ "allow_same_file", "Allow same file",
				"Detect duplicates within the same file." },

			{ "remove_nested", "Remove nested duplicates",
				"Remove redundant contained duplicate pairs." },
		},
	},

	{
		id = "normalization",
		label = "Normalization",
		settings = {
			{ "normalize_identifiers", "Normalize identifiers",
				"Normalize variable and function identifiers." },

			{ "normalize_literals", "Normalize literals",
				"Normalize literal values by their types." },

			{ "ignore_comments", "Ignore comments",
				"Exclude comments from token comparison." },

			{ "preserve_builtin_types", "Preserve builtin types",
				"Keep builtin Go type identifiers unchanged." },

			{ "preserve_builtin_functions", "Preserve builtin functions",
				"Keep builtin Go function identifiers unchanged." },
		},
	},

	{
		id = "scope",
		label = "Scope",
		settings = {
			{ "ignore_tests", "Ignore tests",
				"Exclude Go test files." },

			{ "ignore_generated", "Ignore generated files",
				"Exclude automatically generated Go files." },

			{ "ignore_vendor", "Ignore vendor",
				"Exclude vendor directories." },

			{ "ignore_hidden", "Ignore hidden files",
				"Exclude hidden files and directories." },

			{ "include_functions", "Include functions",
				"Include functions in similarity analysis." },

			{ "include_methods", "Include methods",
				"Include methods in similarity analysis." },

			{ "include_anonymous", "Include anonymous functions",
				"Include function literals in similarity analysis." },

			{ "include_blocks", "Include blocks",
				"Include code blocks in similarity analysis." },

			{ "same_kind_only", "Same kind only",
				"Compare fragments of the same AST kind." },

			{ "excluded_directories", "Excluded directories",
				"Additional directories excluded from analysis." },

			{ "excluded_files", "Excluded files",
				"Additional files excluded from analysis." },
		},
	},

	{
		id = "editor",
		label = "Editor",
		settings = {
			{ "lens", "Duplicate Lens",
				"Display duplicate information above fragments." },

			{ "clickable_lens", "Clickable Lens",
				"Enable interaction with duplicate lenses." },

			{ "signs", "Gutter signs",
				"Display duplicate indicators in the sign column." },

			{ "highlight", "Highlight duplicates",
				"Highlight duplicate fragments in source code." },

			{ "auto_refresh", "Automatic refresh",
				"Refresh analysis after source changes." },

			{ "debounce", "Refresh debounce",
				"Delay before automatic analysis in milliseconds." },
		},
	},

	{
		id = "storage",
		label = "Storage",
		settings = {
			{ "cache", "Enable cache",
				"Reuse cached file analysis results." },

			{ "auto_history", "Automatic history",
				"Save snapshots when project analysis inputs change." },

			{ "max_snapshots", "Maximum snapshots",
				"Maximum saved snapshots. Zero means unlimited." },

			{ "retention_days", "Retention period",
				"Snapshot retention in days. Zero means unlimited." },
		},
	},

	{
		id = "appearance",
		label = "Appearance",
		settings = {
			{ "default_tab", "Default tab",
				"Initial Duplicate Detection tab." },

			{ "default_sort", "Default sorting",
				"Initial result sorting preference." },

			{ "descending", "Descending order",
				"Sort results in descending order by default." },

			{ "show_similarity", "Show similarity",
				"Display similarity information in supported views." },
		},
	},
}

local defaults = config.defaults()
local rules = config.schema()

local function is_percentage(section, key)
	return section == "detection"
		and key == "threshold"
end

local function to_display(section, key, value)
	if is_percentage(section, key) then
		return value * 100
	end

	return value
end

local function from_display(section, key, value)
	if is_percentage(section, key)
		and type(value) == "number" then
		return value / 100
	end

	return value
end

local function get_values(category)
	local values = config.get(category.id)

	for key, value in pairs(values) do
		values[key] = to_display(
			category.id,
			key,
			value
		)
	end

	return values
end

local function build_schema(category)
	local schema = {}

	for _, setting in ipairs(category.settings) do
		local key = setting[1]
		local label = setting[2]

		local default = defaults[category.id][key]

		local rule = rules[
		category.id .. "." .. key
		] or {}

		local kind = type(default)

		if rule.enum then
			kind = "enum"
		elseif kind == "table" then
			kind = "array"
		end

		local minimum = rule.min
		local maximum = rule.max

		if is_percentage(category.id, key) then
			label = label .. " (%)"

			minimum = minimum and minimum * 100
			maximum = maximum and maximum * 100
		end

		table.insert(schema, {
			key = key,
			label = label,
			kind = kind,

			values = rule.enum,

			min = minimum,
			max = maximum,

			default = to_display(
				category.id,
				key,
				default
			),
		})
	end

	return schema
end

local function open_category(category)
	view.open_form({
		title = "Duplicate Settings: "
			.. category.label,

		header = {
			"Global configuration",
			"Changes saved automatically",
			config.get_path(),
		},

		schema = build_schema(category),

		values = get_values(category),

		validate = function(item, value)
			return config.validate(
				category.id,
				item.key,
				from_display(
					category.id,
					item.key,
					value
				)
			)
		end,

		on_change = function(key, value)
			return config.set(
				category.id,
				key,
				from_display(
					category.id,
					key,
					value
				)
			)
		end,

		on_reset = function(key)
			local ok, err = config.reset(
				category.id,
				key
			)

			if not ok then
				return nil, err
			end

			return get_values(category)
		end,

		on_reset_category = function()
			local ok, err = config.reset(
				category.id
			)

			if not ok then
				return nil, err
			end

			return get_values(category)
		end,

		on_reset_all = function()
			local ok, err = config.reset_all()

			if not ok then
				return nil, err
			end

			return get_values(category)
		end,

		reset_prompt =
		"Reset all Duplicate Detection settings?",
	})
end

function M.open()
	vim.ui.select(categories, {
		prompt = "Duplicate Detection Settings",

		format_item = function(category)
			return string.format(
				"%s (%d settings)",
				category.label,
				#category.settings
			)
		end,
	}, function(category)
		if category then
			open_category(category)
		end
	end)
end

return M
