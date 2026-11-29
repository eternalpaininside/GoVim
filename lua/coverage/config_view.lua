local M = {}

local config = require("coverage.config")
local settings = require("core.ui.settings")

local descriptions = {
	runner = {
		description =
		"Go test execution and coverage collection.",

		covermode =
		"Coverage instrumentation mode: set, count or atomic.",

		timeout =
		"Maximum test execution duration, for example 10m or 30s.",

		race =
		"Enable race detection. Requires atomic coverage mode.",

		autosave =
		"Save modified buffers before running coverage.",

		coverpkg =
		"Include project packages in coverage instrumentation.",

		build_tags =
		"Additional Go build tags used during test execution.",

		extra_args =
		"Additional arguments passed to the Go test command.",
	},

	highlight = {
		description =
		"Source code coverage visualization.",

		enabled =
		"Enable coverage highlighting in the editor.",

		mode =
		"Display coverage using signs, backgrounds or both.",

		show_covered =
		"Highlight statements covered by tests.",

		show_uncovered =
		"Highlight statements not covered by tests.",

		show_partial =
		"Display partially covered source lines.",

		priority =
		"Priority of coverage highlight decorations.",
	},

	statistics = {
		description =
		"Coverage statistics, thresholds and presentation.",

		high_threshold =
		"Minimum percentage considered high coverage.",

		medium_threshold =
		"Minimum percentage considered medium coverage.",

		precision =
		"Number of decimal places in coverage percentages.",

		default_sort =
		"Initial sorting criterion for coverage statistics.",

		default_filter =
		"Initial filter applied to coverage statistics.",

		show_progress_bar =
		"Display visual coverage progress bars.",
	},

	history = {
		description =
		"Automatic coverage snapshot management.",

		auto_save =
		"Automatically save coverage results to history.",

		auto_restore =
		"Automatically restore previously collected coverage.",
	},

	comparison = {
		description =
		"Default coverage snapshot comparison settings.",

		default_sort =
		"Initial sorting criterion for comparison results.",

		default_filter =
		"Initial filter applied to comparison results.",

		default_metric =
		"Default metric used when comparing coverage snapshots.",
	},
}

-- Schema conversion

local function build_option(section, source)
	local item = vim.deepcopy(source)

	local metadata = descriptions[section] or {}

	item.description = metadata[item.key] or ""

	if item.kind == "number" then
		item.kind = "integer"
	elseif item.kind == "array" then
		item.element_type = "string"
	end

	local key = item.key

	item.validate = function(value)
		return config.validate(
			section,
			key,
			value
		)
	end

	return item
end

local function build_categories()
	local categories = {}

	for _, section in ipairs(config.schema) do
		local metadata =
			descriptions[section.key] or {}

		local category = {
			id = section.key,
			label = section.label,

			description =
				metadata.description or "",

			options = {},
		}

		for _, source in ipairs(section.options) do
			category.options[#category.options + 1] =
				build_option(
					section.key,
					source
				)
		end

		categories[#categories + 1] = category
	end

	return categories
end

-- Configuration adapter

local function get_values()
	local values = {}

	for _, section in ipairs(config.schema) do
		values[section.key] =
			config.get(section.key)
	end

	return values
end

-- Public API

function M.open()
	return settings.open({
		title = "Coverage Settings",

		categories = build_categories(),

		defaults = config.defaults(),

		adapter = {
			get = get_values,

			set = config.set,

			reset = config.reset,

			reset_category =
				config.reset_category,

			reset_all =
				config.reset_all,
		},
	})
end

return M
