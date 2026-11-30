local M = {}

local config = require("coverage.config")
local settings = require("core.ui.settings")
local adapter = require("core.ui.settings.adapter")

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

function M.open()
	return settings.open(adapter.nested({
		title = "Coverage Settings",
		config = config,
		categories = config.schema,
		descriptions = descriptions,
		integer_numbers = true,
	}))
end

return M
