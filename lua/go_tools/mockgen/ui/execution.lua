local M = {}

local generator = require("go_tools.mockgen.generator")

local statuses = {
	idle = { text = "Idle", color = "muted" },
	running = { text = "Running", color = "yellow" },
	completed = { text = "Completed", color = "green" },
	failed = { text = "Failed", color = "red" },
}

local function info(label, value, color)
	return {
		type = "segments",
		items = {
			{
				text = "  " .. string.format("%-22s", label),
				color = "muted",
			},
			{
				text = tostring(value),
				color = color or "cyan",
			},
		},
	}
end

function M.components(state)
	local run = state.execution

	if not run.options then
		return {
			{
				type = "heading",
				text = "NO GENERATION",
			},
			{
				type = "text",
				text = "  Configure and generate mocks first.",
				color = "muted",
			},
		}
	end

	local options = run.options
	local status = statuses[run.status]

	local duration = (
		(run.finished_at or vim.uv.hrtime())
		- run.started_at
	) / 1e9

	local destination = generator.resolve_destination(options)

	destination = vim.fs.relpath(
		options.root,
		destination
	) or destination

	local components = {
		{
			type = "heading",
			text = "GENERATION OVERVIEW",
		},
		{ type = "space" },

		info("Status", status.text, status.color),
		info("Interfaces", #options.entries),
		info("Duration", string.format("%.2f s", duration)),

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		{
			type = "heading",
			text = "GENERATION INFORMATION",
		},
		{ type = "space" },

		info("Source package", options.entries[1].package),
		info("Target package", options.package),
		info("Destination", destination),
		info("Mode", options.mode),
		info("Formatting", options.auto_format and "Enabled" or "Disabled"),

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		{
			type = "heading",
			text = "RESULT",
		},
		{ type = "space" },
	}

	local message

	if run.status == "running" then
		message = "Generating mocks..."
	elseif run.status == "completed" then
		message = "Mock file generated successfully"
	elseif run.status == "failed" then
		message = run.error or "Generation failed"
	else
		message = "Waiting for generation"
	end

	for _, line in ipairs(vim.split(message, "\n", {
		plain = true,
	})) do
		components[#components + 1] = {
			type = "text",
			text = "  " .. line,
			color = status.color,
		}
	end

	if run.destination then
		components[#components + 1] = {
			type = "text",
			text = "  " .. destination,
			color = "cyan",
		}
	end

	return components
end

function M.tab(state, callbacks)
	return {
		id = "execution",
		label = "Execution",
		navigation = "free",

		components = function()
			return M.components(state)
		end,

		actions = {
			o = {
				handler = callbacks.open_generated,
			},
			r = {
				handler = callbacks.regenerate,
			},
		},

		footer = function()
			return "o Open file | r Regenerate"
				.. " | C Settings | q Close"
		end,
	}
end

return M
