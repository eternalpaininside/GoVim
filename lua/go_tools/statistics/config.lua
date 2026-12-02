local config = require("core.config")

local schema = {
	{
		key = "include_tests",
		label = "Include tests",
		kind = "boolean",
		default = true,
	},
	{
		key = "include_generated",
		label = "Include generated files",
		kind = "boolean",
		default = false,
	},
	{
		key = "include_vendor",
		label = "Include vendor",
		kind = "boolean",
		default = false,
	},
	{
		key = "include_hidden",
		label = "Include hidden files",
		kind = "boolean",
		default = false,
	},
	{
		key = "respect_gitignore",
		label = "Respect gitignore",
		kind = "boolean",
		default = true,
	},
	{
		key = "include_documentation",
		label = "Include documentation",
		kind = "boolean",
		default = true,
	},
	{
		key = "include_configuration",
		label = "Include configuration files",
		kind = "boolean",
		default = true,
	},
	{
		key = "include_dependencies",
		label = "Include dependencies",
		kind = "boolean",
		default = true,
	},
	{
		key = "include_git",
		label = "Include Git statistics",
		kind = "boolean",
		default = true,
	},
	{
		key = "incremental",
		label = "Incremental analysis",
		kind = "boolean",
		default = true,
	},
	{
		key = "autosave",
		label = "Autosave",
		kind = "boolean",
		default = true,
	},
	{
		key = "auto_save_snapshot",
		label = "Auto save snapshot",
		kind = "boolean",
		default = true,
	},
	{
		key = "auto_restore_snapshot",
		label = "Auto restore snapshot",
		kind = "boolean",
		default = true,
	},
	{
		key = "max_history",
		label = "Maximum history size",
		kind = "string",
		default = "0",

		numeric = {
			coerce = true,
			integer = true,
			min = 0,
		},
	},
	{
		key = "batch_size",
		label = "Files per batch",
		kind = "string",
		default = "25",

		numeric = {
			coerce = true,
			integer = true,
			min = 1,
			max = 1000,
		},
	},
	{
		key = "default_tab",
		label = "Default tab",
		kind = "enum",
		values = {
			"Overview",
			"Packages",
			"Files",
			"History",
		},
		default = "Overview",
	},
	{
		key = "default_sort",
		label = "Default sort",
		kind = "enum",
		values = {
			"name",
			"code",
			"lines",
			"comments",
			"complexity",
			"size",
		},
		default = "code",
	},
	{
		key = "descending",
		label = "Sort descending",
		kind = "boolean",
		default = true,
	},
	{
		key = "excluded_directories",
		label = "Excluded directories",
		kind = "array",
		default = {},
		element = {
			kind = "string",
			allow_empty = false,
		},
	},
	{
		key = "excluded_extensions",
		label = "Excluded extensions",
		kind = "array",
		default = {},
		element = {
			kind = "string",
			allow_empty = false,
		},
	},
	{
		key = "default_tab",
		label = "Default tab",
		kind = "enum",

		values = {
			"Overview",
			"Packages",
			"Files",
			"Comparison",
			"History",
		},

		default = "Overview",
	},
}

return config.new({
	title = "Project Statistics",

	directory = vim.fs.joinpath(
		vim.fn.stdpath("data"),
		"project_statistics"
	),

	schema = schema,
})
