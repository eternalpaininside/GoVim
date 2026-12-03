local M = {}

local config = require("go_tools.mockgen.config")
local settings = require("core.ui_v2.settings")
local adapter = require("core.ui_v2.settings.adapter")

local categories = {
	{
		id = "generation",
		label = "Generation",
		description =
		"Mock generation behavior and interface implementation.",

		keys = {
			"mode",
			"interface_assertions",
			"overwrite",
		},
	},

	{
		id = "output",
		label = "Output",
		description =
		"Generated file locations, names and packages.",

		keys = {
			"directory",
			"suffix",
			"prefix",
			"package",
		},
	},

	{
		id = "editor",
		label = "Editor",
		description =
		"Editor behavior before and after mock generation.",

		keys = {
			"autosave",
			"auto_open",
			"auto_format",
		},
	},

	{
		id = "advanced",
		label = "Advanced",
		description =
		"Additional Mock Generator command-line arguments.",

		keys = {
			"build_flags",
			"extra_args",
		},
	},
}

local descriptions = {
	mode =
	"Default mock generation mode: package or source.",

	interface_assertions =
	"Generate compile-time interface implementation assertions.",

	overwrite =
	"Allow overwriting existing generated mock files.",

	directory =
	"Default destination directory for generated mocks.",

	suffix =
	"Suffix appended to generated mock filenames.",

	prefix =
	"Prefix used for generated mock type names.",

	package =
	"Default package name for generated mock files.",

	autosave =
	"Save modified buffers before generating mocks.",

	auto_open =
	"Automatically open generated mock files.",

	auto_format =
	"Automatically format generated mock source code.",

	build_flags =
	"Additional build flags passed to the generator.",

	extra_args =
	"Additional command-line arguments passed to mockgen.",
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
