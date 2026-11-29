local M = {}

local core = require("core.config")

local config_path = vim.fn.stdpath("data")
	.. "/duplicates/config.json"

local defaults = {
	detection = {
		exact = true,
		structural = true,
		similar = true,

		min_tokens = 60,
		min_lines = 10,

		threshold = 0.85,
		qgram_size = 3,

		allow_same_file = true,
		remove_nested = true,
	},

	normalization = {
		normalize_identifiers = true,
		normalize_literals = true,

		ignore_comments = false,

		preserve_builtin_types = true,
		preserve_builtin_functions = true,
	},

	scope = {
		ignore_tests = true,
		ignore_generated = true,
		ignore_vendor = true,
		ignore_hidden = true,

		include_functions = true,
		include_methods = true,
		include_anonymous = true,
		include_blocks = true,

		same_kind_only = true,

		excluded_directories = {},
		excluded_files = {},
	},

	editor = {
		lens = true,
		clickable_lens = true,

		signs = true,
		highlight = false,

		auto_refresh = true,
		debounce = 1000,
	},

	storage = {
		cache = true,
		auto_history = true,

		max_snapshots = 0,
		retention_days = 0,
	},

	appearance = {
		default_tab = "overview",
		default_sort = "size",

		descending = true,
		show_similarity = true,
	},
}

local rules = {
	["detection.min_tokens"] = {
		min = 1,
		max = 100000,
		integer = true,
	},

	["detection.min_lines"] = {
		min = 1,
		max = 100000,
		integer = true,
	},

	["detection.threshold"] = {
		min = 0.01,
		max = 1,
	},

	["detection.qgram_size"] = {
		min = 1,
		max = 32,
		integer = true,
	},

	["editor.debounce"] = {
		min = 100,
		max = 60000,
		integer = true,
	},

	["storage.max_snapshots"] = {
		min = 0,
		max = 100000,
		integer = true,
	},

	["storage.retention_days"] = {
		min = 0,
		max = 36500,
		integer = true,
	},

	["appearance.default_tab"] = {
		enum = {
			"overview",
			"groups",
			"files",
			"packages",
			"history",
		},
	},

	["appearance.default_sort"] = {
		enum = {
			"size",
			"similarity",
			"occurrences",
			"density",
			"name",
		},
	},
}

local function validate(section, key, value)
	local category = defaults[section]

	if not category then
		return false, "Unknown section: " .. section
	end

	local expected = category[key]

	if expected == nil then
		return false, "Unknown setting: " .. key
	end

	if type(value) ~= type(expected) then
		return false, "Invalid value type"
	end

	local rule = rules[section .. "." .. key]

	if type(value) == "number" then
		if value ~= value
			or value == math.huge
			or value == -math.huge then
			return false, "Invalid number"
		end
	end

	if rule then
		if rule.min and value < rule.min then
			return false, "Value below minimum"
		end

		if rule.max and value > rule.max then
			return false, "Value above maximum"
		end

		if rule.integer and value % 1 ~= 0 then
			return false, "Expected integer"
		end

		if rule.enum
			and not vim.tbl_contains(
				rule.enum,
				value
			) then
			return false, "Invalid option"
		end
	end

	if type(expected) == "table" then
		if not vim.islist(value) then
			return false, "Expected array"
		end

		for _, item in ipairs(value) do
			if type(item) ~= "string"
				or item == "" then
				return false, "Invalid array item"
			end
		end
	end

	return true
end

M = core.nested({
	title = "Duplicate Detection",
	path = config_path,

	defaults = defaults,
	validate = validate,

	section_reset = true,
	emit_state = true,
})

function M.schema()
	return vim.deepcopy(rules)
end

function M.scanner_options()
	local scope = M.get("scope")

	return {
		ignore_tests = scope.ignore_tests,
		ignore_generated = scope.ignore_generated,
		ignore_vendor = scope.ignore_vendor,
		ignore_hidden = scope.ignore_hidden,

		excluded_directories =
			scope.excluded_directories,

		excluded_files =
			scope.excluded_files,
	}
end

function M.detector_options(mode)
	local options = M.get("normalization")
	local detection = M.get("detection")

	options.mode = mode or "structural"

	options.min_tokens =
		detection.min_tokens

	options.min_lines =
		detection.min_lines

	options.allow_same_file =
		detection.allow_same_file

	return options
end

function M.similarity_options()
	local options = M.detector_options()

	local detection = M.get("detection")
	local scope = M.get("scope")

	options.mode = nil

	options.threshold =
		detection.threshold

	options.qgram_size =
		detection.qgram_size

	options.include_functions =
		scope.include_functions

	options.include_methods =
		scope.include_methods

	options.include_anonymous =
		scope.include_anonymous

	options.include_blocks =
		scope.include_blocks

	options.same_kind_only =
		scope.same_kind_only

	return options
end

function M.grouping_options()
	return {
		remove_nested =
			M.get("detection", "remove_nested"),
	}
end

function M.statistics_options()
	return {
		ignore_comments =
			M.get("normalization", "ignore_comments"),
	}
end

return M
