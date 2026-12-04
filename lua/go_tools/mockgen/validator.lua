local M = {}

local generator = require("go_tools.mockgen.generator")
local origin = require("go_tools.mockgen.origin")

local function add(report, task, severity, code, message, recommendation)
	local diagnostic = {
		task_id = task.id,
		severity = severity,
		code = code,
		message = message,
		recommendation = recommendation,
	}

	table.insert(report.diagnostics, diagnostic)

	if not report.by_task[task.id] then
		report.by_task[task.id] = {}
	end

	table.insert(
		report.by_task[task.id],
		diagnostic
	)

	if severity == "error" then
		report.errors = report.errors + 1
	else
		report.warnings = report.warnings + 1
	end
end

local function validate_destination(task, report)
	local options = task.options
	local destination = generator.resolve_destination(options)
	local stat = vim.uv.fs_lstat(destination)

	if not stat or stat.type ~= "file" then
		return
	end

	if not options.overwrite then
		return
	end

	local metadata = generator.get_metadata(destination)

	if not metadata then
		add(
			report,
			task,
			"error",
			"UNMANAGED_FILE",
			"Destination is not managed by GoVim",
			"Choose another destination"
		)

		return
	end

	add(
		report,
		task,
		"warning",
		"OVERWRITE",
		"Existing mock will be replaced"
	)
end

local function validate_strategy(task, report)
	local options = task.options
	local first = options.entries[1]

	if not first then
		return
	end


	if origin.is_external(first) then
		if task.strategy ~= "centralized" then
			add(
				report,
				task,
				"error",
				"EXTERNAL_SOURCE_STRATEGY",
				"External interfaces require centralized mocks",
				"Use Auto or Centralized"
			)
		end

		for _, entry in ipairs(options.entries) do
			if entry.name:match("^[a-z_]") then
				add(
					report,
					task,
					"error",
					"UNEXPORTED_EXTERNAL_INTERFACE",
					"External interface is not exported: "
					.. entry.name,
					"Select an exported interface"
				)
			end
		end

		return
	end

	if task.strategy == "same_package" then
		return
	end

	if first.package == "main" then
		add(
			report,
			task,
			"error",
			"MAIN_PACKAGE",
			"External mocks for package main are unsupported",
			"Use Same package"
		)

		return
	end

	for _, entry in ipairs(options.entries) do
		if entry.name:match("^[a-z]") then
			add(
				report,
				task,
				"warning",
				"UNEXPORTED_INTERFACE",
				"Interface is not exported: " .. entry.name,
				"Consider Same package"
			)
		end
	end

	if task.strategy == "centralized" then
		add(
			report,
			task,
			"warning",
			"POTENTIAL_IMPORT_CYCLE",
			"Mock may depend on its source package",
			"Use Same package for internal tests"
		)
	end
end

local function validate_task(task, report)
	local valid, err = generator.validate(task.options)

	if not valid then
		add(
			report,
			task,
			"error",
			"INVALID_OPTIONS",
			err or "Invalid generation options"
		)
	end

	validate_destination(task, report)
	validate_strategy(task, report)
end

local function validate_conflicts(tasks, report)
	local destinations = {}
	local names = {}

	local function register(
		registry, key, task, code, message, recommendation
	)
		local previous = registry[key]

		if previous then
			add(
				report,
				previous,
				"error",
				code,
				message,
				recommendation
			)

			add(
				report,
				task,
				"error",
				code,
				message,
				recommendation
			)
		else
			registry[key] = task
		end
	end

	for _, task in ipairs(tasks) do
		local options = task.options
		local destination =
			generator.resolve_destination(options)

		register(
			destinations,
			destination,
			task,
			"DESTINATION_CONFLICT",
			"Multiple tasks target the same file",
			"Change destination or file strategy"
		)

		local directory = vim.fs.dirname(destination)

		for _, name in pairs(options.mock_names) do
			local key = directory
				.. ":" .. options.package
				.. ":" .. name

			register(
				names,
				key,
				task,
				"MOCK_NAME_CONFLICT",
				"Duplicate mock name: " .. name,
				"Change mock name"
			)
		end
	end
end

function M.validate(tasks)
	local report = {
		valid = false,
		errors = 0,
		warnings = 0,
		diagnostics = {},
		by_task = {},
	}

	if #tasks == 0 then
		report.errors = 1

		table.insert(report.diagnostics, {
			severity = "error",
			code = "EMPTY_PLAN",
			message = "No generation tasks",
		})

		return report
	end

	for _, task in ipairs(tasks) do
		validate_task(task, report)
	end

	validate_conflicts(tasks, report)

	report.valid = report.errors == 0

	return report
end

return M
