local M = {}

local planner = require("go_tools.mockgen.planner")
local validator = require("go_tools.mockgen.validator")
local config = require("go_tools.mockgen.config")
local interfaces = require("go_tools.mockgen.ui.interfaces")

function M.defaults()
	local settings = planner.defaults()
	local defaults = config.get()

	for _, key in ipairs({
		"directory",
		"prefix",
		"overwrite",
		"autosave",
		"auto_format",
		"build_flags",
		"extra_args",
	}) do
		settings[key] = vim.deepcopy(defaults[key])
	end

	return settings
end

local function create_fields(settings)
	local fields = {
		{
			key = "destination_strategy",
			label = "Destination strategy",
			values = {
				"auto",
				"same_package",
				"external_test",
				"centralized",
			},
		},
		{
			key = "file_strategy",
			label = "File strategy",
			values = {
				"interface",
				"package",
			},
		},
		{
			key = "interface_assertions",
			label = "Interface assertions",
			values = {
				"auto",
				"always",
				"never",
			},
		},
		{
			key = "directory",
			label = "Centralized directory",
			allow_empty = false,
		},
		{
			key = "prefix",
			label = "Mock name prefix",
		},
		{
			key = "overwrite",
			label = "Overwrite existing mocks",
		},
		{
			key = "autosave",
			label = "Autosave",
		},
		{
			key = "auto_format",
			label = "Format generated files",
		},
		{
			key = "build_flags",
			label = "Build flags",
		},
		{
			key = "extra_args",
			label = "Extra arguments",
			kind = "array",
			element_type = "string",
		},
	}

	for _, field in ipairs(fields) do
		field.default = vim.deepcopy(
			settings[field.key]
		)
	end

	return fields
end

local function append(components, component)
	components[#components + 1] = component
end

local function text(components, message, color)
	for _, line in ipairs(vim.split(
		tostring(message),
		"\n",
		{ plain = true }
	)) do
		append(components, {
			type = "text",
			text = "  " .. line,
			color = color or "text",
		})
	end
end

local function section(components, title)
	vim.list_extend(components, {
		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },
		{
			type = "heading",
			text = title,
		},
		{ type = "space" },
	})
end

local function create_plan(state, settings)
	local entries = interfaces.selected(state)

	local tasks, err = planner.create(
		entries,
		settings
	)

	if not tasks then
		return nil, nil, err
	end

	return tasks, validator.validate(tasks)
end

local function render_plan(components, state)
	local tasks, report, err = create_plan(
		state,
		state.generation
	)

	section(components, "GENERATION PLAN")

	if not tasks then
		text(components, err, "red")
		return
	end

	append(components, {
		type = "segments",
		items = {
			{ text = "  Files: ",      color = "muted" },
			{ text = tostring(#tasks), color = "cyan" },
			{ text = "    Errors: ",   color = "muted" },
			{
				text = tostring(report.errors),
				color = report.errors > 0
					and "red" or "green",
			},
			{ text = "    Warnings: ", color = "muted" },
			{
				text = tostring(report.warnings),
				color = report.warnings > 0
					and "yellow" or "green",
			},
		},
	})

	append(components, { type = "space" })

	for _, task in ipairs(tasks) do
		local options = task.options
		local names = {}

		for _, entry in ipairs(options.entries) do
			names[#names + 1] = entry.name
		end

		local diagnostics =
			report.by_task[task.id] or {}

		local color = "green"
		local status = "READY"

		for _, diagnostic in ipairs(diagnostics) do
			if diagnostic.severity == "error" then
				color = "red"
				status = "BLOCKED"
				break
			end

			color = "yellow"
			status = "WARNING"
		end

		append(components, {
			type = "segments",
			items = {
				{
					text = "  [" .. status .. "] ",
					color = color,
				},
				{
					text = table.concat(names, ", "),
					color = "cyan",
				},
			},
		})

		text(
			components,
			"  " .. options.destination,
			"muted"
		)

		text(
			components,
			"  Package: " .. options.package,
			"muted"
		)

		append(components, { type = "space" })
	end

	if #report.diagnostics > 0 then
		section(components, "DIAGNOSTICS")

		for _, diagnostic in ipairs(report.diagnostics) do
			local color =
				diagnostic.severity == "error"
				and "red" or "yellow"

			text(
				components,
				diagnostic.code,
				color
			)

			if diagnostic.task_id then
				text(
					components,
					diagnostic.task_id,
					"muted"
				)
			end

			text(
				components,
				diagnostic.message,
				color
			)

			if diagnostic.recommendation then
				text(
					components,
					"Recommendation: "
					.. diagnostic.recommendation,
					"cyan"
				)
			end

			append(components, { type = "space" })
		end
	end

	if not report.valid then
		text(
			components,
			"Generation blocked",
			"red"
		)
	end
end

function M.components(state, callbacks)
	callbacks.sync_generation()

	local settings = state.generation

	if not settings then
		return {
			{
				type = "heading",
				text = "NO INTERFACES SELECTED",
			},
			{
				type = "text",
				text = "  Select interfaces first.",
				color = "muted",
			},
		}
	end

	local entries = interfaces.selected(state)
	local packages = {}

	for _, entry in ipairs(entries) do
		packages[entry.directory] = true
	end

	local components = {
		{
			type = "heading",
			text = "SELECTED INTERFACES",
		},
		{
			type = "segments",
			items = {
				{ text = "  Interfaces: ",   color = "muted" },
				{ text = tostring(#entries), color = "cyan" },
				{ text = "    Packages: ",   color = "muted" },
				{
					text = tostring(vim.tbl_count(packages)),
					color = "cyan",
				},
			},
		},
		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },
	}

	append(components, {
		type = "form",

		id = "mockgen_configuration:"
			.. tostring(state.generation_revision),

		title = "GENERATION OPTIONS",

		fields = create_fields(M.defaults()),
		values = vim.deepcopy(settings),

		submit_label = "Generate",

		on_change = function(updated)
			if type(updated) == "table" then
				state.generation = vim.tbl_extend(
					"force",
					state.generation,
					updated
				)
			end

			state.generation_error = nil
			return true
		end,

		on_reset_all = function()
			state.generation = M.defaults()
			state.generation_error = nil
			return true
		end,

		on_submit = function(updated, screen)
			state.generation = vim.tbl_extend(
				"force",
				state.generation,
				updated
			)

			local tasks, report, err = create_plan(
				state,
				state.generation
			)

			if not tasks or not report.valid then
				state.generation_error =
					err or "Resolve validation errors"

				screen:render()
				return
			end

			state.generation_error = nil

			callbacks.generate(tasks)
		end,
	})

	render_plan(components, state)

	if state.generation_error then
		text(
			components,
			state.generation_error,
			"red"
		)
	end

	return components
end

function M.tab(state, callbacks)
	return {
		id = "configuration",
		label = "Configuration",
		navigation = "selectable",

		components = function()
			return M.components(state, callbacks)
		end,

		footer = function()
			return "Enter Edit | r Reset | R Reset all"
				.. " | g Generate | C Settings | q Close"
		end,
	}
end

return M
