local config = require("core.config")

local schema = {
	{
		key = "directory",
		label = "Destination directory",
		kind = "string",
		default = "mocks",
	},
	{
		key = "prefix",
		label = "Mock name prefix",
		kind = "string",
		default = "Mock",
	},
	{
		key = "auto_format",
		label = "Auto format",
		kind = "boolean",
		default = true,
	},
	{
		key = "overwrite",
		label = "Overwrite",
		kind = "boolean",
		default = false,
	},
	{
		key = "autosave",
		label = "Autosave",
		kind = "boolean",
		default = true,
	},
	{
		key = "build_flags",
		label = "Build flags",
		kind = "string",
		default = "",
	},
	{
		key = "extra_args",
		label = "Extra arguments",
		kind = "array",
		default = {},
		element = {
			kind = "string",
			allow_empty = false,
			forbidden = { "\0" },
		},
	},
	{
		key = "destination_strategy",
		label = "Destination strategy",
		kind = "enum",
		values = {
			"auto",
			"same_package",
			"external_test",
			"centralized",
		},
		default = "auto",
	},
	{
		key = "file_strategy",
		label = "File strategy",
		kind = "enum",
		values = { "interface", "package" },
		default = "interface",
	},
	{
		key = "interface_assertions",
		label = "Interface assertions",
		kind = "enum",
		values = { "auto", "always", "never" },
		default = "auto",
	},
}

for _, item in ipairs(schema) do
	if item.kind == "string" then
		item.forbidden = { "\0", "\n" }
	end
end

return config.new({
	title = "Mock Generator",

	directory = vim.fs.joinpath(
		vim.fn.stdpath("data"),
		"mockgen"
	),

	schema = schema,
})
