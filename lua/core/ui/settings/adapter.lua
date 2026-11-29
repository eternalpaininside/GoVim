local M = {}

function M.flat(options)
	local config = options.config
	local numeric = options.numeric or {}
	local descriptions = options.descriptions or {}

	local schema_index = {}
	local category_index = {}
	local categories = {}

	for _, item in ipairs(config.schema) do
		schema_index[item.key] = item
	end

	local function to_ui(key, value)
		if numeric[key] then
			return tonumber(value)
		end

		return vim.deepcopy(value)
	end

	local function to_config(key, value)
		if numeric[key] then
			return tostring(value)
		end

		return vim.deepcopy(value)
	end

	local function build_option(key)
		local source = assert(
			schema_index[key],
			"Unknown setting: " .. key
		)

		local item = vim.deepcopy(source)
		local rule = numeric[key]

		item.description = descriptions[key]
			or source.description or ""

		if rule then
			item.kind = "integer"
			item.min = rule.min
			item.max = rule.max
			item.default = tonumber(source.default)
		elseif item.kind == "array" then
			item.element_type = "string"
		elseif item.kind == "string" then
			item.allow_empty = options.allow_empty
		end

		item.validate = function(value)
			if not config.validate(
					source,
					to_config(key, value)
				) then
				return false, "Invalid setting: " .. key
			end

			return true
		end

		return item
	end

	for _, category in ipairs(options.categories) do
		category_index[category.id] = category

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

		categories[#categories + 1] = entry
	end

	local function group_values(values)
		local result = {}

		for _, category in ipairs(options.categories) do
			local entry = {}

			for _, key in ipairs(category.keys) do
				entry[key] = to_ui(key, values[key])
			end

			result[category.id] = entry
		end

		return result
	end

	return {
		title = options.title,
		categories = categories,
		defaults = group_values(config.defaults()),

		adapter = {
			get = function()
				return group_values(config.get())
			end,

			set = function(_, key, value)
				return config.set(key, to_config(key, value))
			end,

			reset = function(_, key)
				return config.reset(key)
			end,

			reset_category = function(id)
				local category = category_index[id]

				if not category then
					return nil, "Unknown category: " .. id
				end

				return config.reset_many(category.keys)
			end,

			reset_all = config.reset_all,
		},
	}
end

local function infer_kind(default, rule)
	if rule.enum then
		return "enum"
	end

	local kind = type(default)

	if kind == "number" then
		return rule.integer and "integer" or "number"
	elseif kind == "table" then
		return "array"
	end

	return kind
end

function M.nested(options)
	local config = options.config
	local defaults = config.defaults()
	local descriptions = options.descriptions or {}
	local overrides = options.overrides or {}
	local rules = options.rules or {}

	local categories = {}

	local function build_option(section, source)
		local key = source.key
		local item = vim.deepcopy(source)

		local metadata = descriptions[section] or {}

		item.description =
			metadata[key] or item.description or ""

		if not item.kind then
			local rule = rules[section .. "." .. key] or {}

			item.kind = infer_kind(
				defaults[section][key],
				rule
			)

			item.min = rule.min
			item.max = rule.max
			item.values = vim.deepcopy(rule.enum)
		end

		if options.integer_numbers
			and item.kind == "number" then
			item.kind = "integer"
		end

		if item.kind == "array" then
			item.element_type = "string"
		end

		local override = overrides[section .. "." .. key]

		if override then
			item = vim.tbl_extend(
				"force",
				item,
				override
			)
		end

		item.validate = function(value)
			return config.validate(section, key, value)
		end

		return item
	end

	for _, source in ipairs(options.categories) do
		local id = source.id or source.key
		local metadata = descriptions[id] or {}

		local category = {
			id = id,
			label = source.label,
			description =
				metadata.description
				or source.description
				or "",
			options = {},
		}

		for _, definition in ipairs(
			source.options or source.settings
		) do
			local item = definition

			if not definition.key then
				item = {
					key = definition[1],
					label = definition[2],
					description = definition[3],
				}
			end

			category.options[#category.options + 1] =
				build_option(id, item)
		end

		categories[#categories + 1] = category
	end

	return {
		title = options.title,
		categories = categories,
		defaults = defaults,

		adapter = {
			get = config.get,
			set = config.set,
			reset = config.reset,
			reset_category = config.reset_category,
			reset_all = config.reset_all,
		},
	}
end

return M
