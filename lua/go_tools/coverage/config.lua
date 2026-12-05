local M = {}

local core = require("core.config")

local defaults = {
	runner = {
		covermode = "atomic",
		timeout = "10m",
		race = false,
		autosave = true,
		coverpkg = false,
		build_tags = "",
		extra_args = {},
	},

	highlight = {
		enabled = true,
		mode = "both",
		show_covered = true,
		show_uncovered = true,
		show_partial = true,
		priority = 5,
	},

	statistics = {
		high_threshold = 80,
		medium_threshold = 50,
		precision = 2,
		default_sort = "name",
		default_filter = "all",
		show_progress_bar = true,
	},

	history = {
		auto_save = true,
		auto_restore = true,
	},

	comparison = {
		default_sort = "name",
		default_filter = "all",
		default_metric = "percent",
	},
}

local function option(key, label, kind, extra)
	return vim.tbl_extend("force", {
		key = key,
		label = label,
		kind = kind,
	}, extra or {})
end

local function enum(key, label, values)
	return option(key, label, "enum", {
		values = values,
	})
end

local function number(key, label, min, max)
	return option(key, label, "number", {
		min = min,
		max = max,
	})
end

M.schema = {
	{
		key = "runner",
		label = "Runner",

		options = {
			enum("covermode", "Coverage mode", {
				"set", "count", "atomic",
			}),

			option("timeout", "Timeout", "string"),
			option("race", "Race detector", "boolean"),
			option("autosave", "Autosave", "boolean"),
			option("coverpkg", "Cover packages", "boolean"),
			option("build_tags", "Build tags", "string"),
			option("extra_args", "Extra arguments", "array"),
		},
	},

	{
		key = "highlight",
		label = "Highlighting",

		options = {
			option("enabled", "Enabled", "boolean"),

			enum("mode", "Display mode", {
				"sign", "background", "both",
			}),

			option("show_covered", "Show covered", "boolean"),
			option("show_uncovered", "Show uncovered", "boolean"),
			option("show_partial", "Show partial", "boolean"),

			number("priority", "Priority", 0, 1000),
		},
	},

	{
		key = "statistics",
		label = "Statistics",

		options = {
			number("high_threshold", "High threshold", 0, 100),
			number("medium_threshold", "Medium threshold", 0, 100),
			number("precision", "Decimal places", 0, 6),

			enum("default_sort", "Default sort", {
				"name",
				"coverage_asc",
				"coverage_desc",
				"statements",
				"uncovered",
			}),

			enum("default_filter", "Default filter", {
				"all",
				"incomplete",
				"covered",
				"uncovered",
			}),

			option(
				"show_progress_bar",
				"Progress bars",
				"boolean"
			),
		},
	},

	{
		key = "history",
		label = "History",

		options = {
			option("auto_save", "Autosave", "boolean"),
			option("auto_restore", "Auto restore", "boolean"),
		},
	},

	{
		key = "comparison",
		label = "Comparison",

		options = {
			enum("default_sort", "Default sort", {
				"name",
				"improved",
				"regressed",
				"absolute",
				"highest",
				"lowest",
			}),

			enum("default_filter", "Default filter", {
				"all",
				"changed",
				"improved",
				"regressed",
				"added",
				"removed",
				"unchanged",
				"unavailable",
			}),

			enum("default_metric", "Default metric", {
				"percent",
				"statements",
				"covered",
				"uncovered",
			}),
		},
	},
}

local directory = vim.fs.joinpath(
	vim.fn.stdpath("data"),
	"coverage"
)

local path = vim.fs.joinpath(
	directory,
	"config.json"
)

local schema_index = {}

for _, section in ipairs(M.schema) do
	schema_index[section.key] = {}

	for _, item in ipairs(section.options) do
		schema_index[section.key][item.key] = item
	end
end

local function validate_duration(value)
	if value == "0" then
		return true
	end

	local remaining = value

	while remaining ~= "" do
		local amount, unit = remaining:match(
			"^(%d+%.?%d*)([a-z]+)"
		)

		if not amount or not unit then
			return false
		end

		local valid_units = {
			ns = true,
			us = true,
			ms = true,
			s = true,
			m = true,
			h = true,
		}

		if not valid_units[unit] then
			return false
		end

		remaining = remaining:sub(
			#amount + #unit + 1
		)
	end

	return value ~= ""
end

function M.validate(section, key, value)
	local options = schema_index[section]
	local item = options and options[key]

	if not item then
		return nil, "Unknown setting"
	end

	if item.kind == "boolean" then
		if type(value) ~= "boolean" then
			return nil, "Expected boolean"
		end
	elseif item.kind == "enum" then
		if not vim.tbl_contains(item.values, value) then
			return nil, "Invalid option"
		end
	elseif item.kind == "number" then
		if type(value) ~= "number"
			or value % 1 ~= 0
			or value < item.min
			or value > item.max then
			return nil, string.format(
				"Expected integer between %d and %d",
				item.min,
				item.max
			)
		end
	elseif item.kind == "string" then
		if type(value) ~= "string" then
			return nil, "Expected string"
		end

		if value:find("\0", 1, true) then
			return nil, "Invalid string"
		end
	elseif item.kind == "array" then
		if type(value) ~= "table"
			or not vim.islist(value) then
			return nil, "Expected array"
		end

		for _, argument in ipairs(value) do
			if type(argument) ~= "string"
				or argument == ""
				or argument:find("\0", 1, true) then
				return nil, "Invalid argument"
			end

			local flag = argument:match(
				"^([^=]+)"
			)

			local reserved = {
				["-cover"] = true,
				["-covermode"] = true,
				["-coverprofile"] = true,
				["-coverpkg"] = true,
				["-race"] = true,
				["-timeout"] = true,
				["-count"] = true,
				["-tags"] = true,
				["-args"] = true,
				["--"] = true,
			}

			flag = flag:gsub("^%-%-", "-")

			if reserved[flag] then
				return nil,
					"Reserved argument: " .. argument
			end
		end
	end

	if section == "runner"
		and key == "timeout"
		and not validate_duration(value) then
		return nil, "Invalid Go duration"
	end

	return true
end

local function validate_config(values)
	for _, section in ipairs(M.schema) do
		for _, item in ipairs(section.options) do
			local ok, err = M.validate(
				section.key,
				item.key,
				values[section.key][item.key]
			)

			if not ok then
				return nil, err
			end
		end
	end

	if values.runner.race
		and values.runner.covermode ~= "atomic" then
		return nil,
			"Race detector requires atomic coverage mode"
	end

	if values.statistics.medium_threshold
		> values.statistics.high_threshold then
		return nil,
			"Medium threshold cannot exceed high threshold"
	end

	if values.comparison.default_metric == "statements"
		and (
			values.comparison.default_filter == "improved"
			or values.comparison.default_filter == "regressed"
		) then
		return nil,
			"Improved/regressed filters require a coverage metric"
	end

	return true
end

local function normalize(values, section, key, value)
	if section ~= "runner" then
		return
	end

	if key == "race" and value then
		values.runner.covermode = "atomic"
	elseif key == "covermode"
		and value ~= "atomic" then
		values.runner.race = false
	end
end

local config = core.nested({
	title = "Coverage Settings",
	path = path,

	defaults = defaults,

	validate = M.validate,
	validate_config = validate_config,
	normalize = normalize,

	expose_sections = true,
	autoload = true,
})

config.schema = M.schema

return config
