local M = {}

local config = require("go_tools.statistics.config")
local settings = require("core.ui.settings")
local adapter = require("core.ui.settings.adapter")

local categories = {
	{
		id = "scope",
		label = "Scope",
		description =
		"Control which project files are included in analysis.",

		keys = {
			"include_tests",
			"include_generated",
			"include_vendor",
			"include_hidden",
			"respect_gitignore",
		},
	},

	{
		id = "content",
		label = "Content",
		description =
		"Additional project content and repository statistics.",

		keys = {
			"include_documentation",
			"include_configuration",
			"include_dependencies",
			"include_git",
		},
	},

	{
		id = "performance",
		label = "Performance",
		description =
		"Analysis execution and incremental processing.",

		keys = {
			"incremental",
			"autosave",
			"batch_size",
		},
	},

	{
		id = "history",
		label = "History",
		description =
		"Automatic snapshots and history retention.",

		keys = {
			"auto_save_snapshot",
			"auto_restore_snapshot",
			"max_history",
		},
	},

	{
		id = "appearance",
		label = "Appearance",
		description =
		"Default statistics presentation and sorting.",

		keys = {
			"default_tab",
			"default_sort",
			"descending",
		},
	},

	{
		id = "exclusions",
		label = "Exclusions",
		description =
		"Additional file and directory exclusion rules.",

		keys = {
			"excluded_directories",
			"excluded_extensions",
		},
	},
}

local descriptions = {
	include_tests =
	"Include test files in project statistics.",

	include_generated =
	"Include automatically generated source files.",

	include_vendor =
	"Include vendored dependencies.",

	include_hidden =
	"Include hidden files and directories.",

	respect_gitignore =
	"Respect project Git ignore rules during scanning.",

	include_documentation =
	"Include documentation files in project statistics.",

	include_configuration =
	"Include project configuration files.",

	include_dependencies =
	"Include dependency-related files in analysis.",

	include_git =
	"Include Git repository statistics.",

	incremental =
	"Reuse previous analysis results for unchanged files.",

	autosave =
	"Save modified buffers before project analysis.",

	batch_size =
	"Number of files processed in a single analysis batch.",

	auto_save_snapshot =
	"Automatically save project statistics snapshots.",

	auto_restore_snapshot =
	"Restore previously saved project statistics.",

	max_history =
	"Maximum number of history snapshots. Zero means unlimited.",

	default_tab =
	"Initial tab of the project statistics window.",

	default_sort =
	"Initial sorting criterion for project statistics.",

	descending =
	"Sort statistics in descending order by default.",

	excluded_directories =
	"Additional directories excluded from project analysis.",

	excluded_extensions =
	"Additional file extensions excluded from analysis.",
}

local numeric = {
	batch_size = {
		min = 1,
		max = 1000,
	},

	max_history = {
		min = 0,
	},
}

function M.open()
    return settings.open(adapter.flat({
        title = "Project Statistics Settings",
        config = config,
        categories = categories,
        descriptions = descriptions,
        numeric = numeric,
    }))
end

return M
