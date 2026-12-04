local M = {}

local config = require("go_tools.mockgen.config")
local settings = require("core.ui_v2.settings")
local adapter = require("core.ui_v2.settings.adapter")

local categories = {
	{
		id = "generation",
		label = "Generation",
		description = "Mock generation strategies and behavior.",
		keys = {
			"destination_strategy",
			"file_strategy",
			"interface_assertions",
			"overwrite",
		},
	},
	{
		id = "output",
		label = "Output",
		description = "Generated file locations and names.",
		keys = {
			"directory",
			"prefix",
		},
	},
	{
		id = "editor",
		label = "Editor",
		description = "Editor behavior during generation.",
		keys = {
			"autosave",
			"auto_format",
		},
	},
	{
		id = "advanced",
		label = "Advanced",
		description = "Additional generator arguments.",
		keys = {
			"build_flags",
			"extra_args",
		},
	},
}

local descriptions = {
	interface_assertions =
	"Generate compile-time interface implementation assertions.",

	overwrite =
	"Allow overwriting existing generated mock files.",

	directory =
	"Default destination directory for generated mocks.",

	prefix =
	"Prefix used for generated mock type names.",

	autosave =
	"Save modified buffers before generating mocks.",

	auto_format =
	"Automatically format generated mock source code.",

	build_flags =
	"Additional build flags passed to the generator.",

	extra_args =
	"Additional command-line arguments passed to mockgen.",

	destination_strategy =
	"Default strategy for placing generated mocks.",

	file_strategy =
	"Generate one file per interface or per package.",
}

function M.open()
	return settings.open(adapter.flat({
		title = "Mock Generator Settings",
		config = config,
		categories = categories,
		descriptions = descriptions,
		allow_empty = true,
	}))
end

return M
