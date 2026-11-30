local M = {}
local config = require("go_tools.mockgen.config")

function M.open_form(options)
    options.validate = options.validate or config.validate
    return require("core.ui").form(options)
end

function M.open(options, callback)
	local values = vim.deepcopy(options)

	if values.interface_assertions == nil then
		values.interface_assertions =
			config.get().interface_assertions ~= false
	end

	local schema = {
		{
			key = "destination",
			label = "Destination",
			kind = "string",
		},
		{
			key = "package",
			label = "Package",
			kind = "string",
		},
		{
			key = "mode",
			label = "Generation mode",
			kind = "enum",
			values = { "package", "source" },
		},
		{
			key = "interface_assertions",
			label = "Interface assertions",
			kind = "boolean",
		},
	}

	local header = {
		"Selected interfaces: " .. #options.entries,
	}

	for _, entry in ipairs(options.entries) do
		table.insert(
			header,
			entry.package .. "." .. entry.name
		)

		local key = "mock_name_" .. entry.name

		values[key] = options.mock_names[entry.name]
			or "Mock" .. entry.name

		table.insert(schema, {
			key = key,
			label = "Name: " .. entry.name,
			kind = "string",
		})
	end

	table.insert(
		header,
		"Source mode generates all interfaces in the file."
	)

	vim.list_extend(schema, {
		{
			key = "build_flags",
			label = "Build flags",
			kind = "string",
		},
		{
			key = "extra_args",
			label = "Extra arguments",
			kind = "array",
		},
		{
			key = "auto_open",
			label = "Auto open",
			kind = "boolean",
		},
		{
			key = "auto_format",
			label = "Auto format",
			kind = "boolean",
		},
		{
			key = "overwrite",
			label = "Overwrite",
			kind = "boolean",
		},
		{
			key = "autosave",
			label = "Autosave",
			kind = "boolean",
		},
	})

	return M.open_form({
		title = "Generate Mock",
		header = header,
		schema = schema,
		values = values,
        validate = config.validate,

		on_generate = function(updated, close)
			for _, entry in ipairs(updated.entries) do
				local key = "mock_name_" .. entry.name

				updated.mock_names[entry.name] =
					updated[key]

				updated[key] = nil
			end

			callback(updated, close)
		end,
	})
end

return M
