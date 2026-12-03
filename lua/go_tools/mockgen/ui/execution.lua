local M = {}

local statuses = {
	idle = { text = "Idle", color = "muted" },
	pending = { text = "Pending", color = "muted" },
	running = { text = "Running", color = "yellow" },
	completed = { text = "Completed", color = "green" },
	failed = { text = "Failed", color = "red" },
	partial = { text = "Partial", color = "yellow" },
	blocked = { text = "Blocked", color = "red" },
	skipped = { text = "Skipped", color = "muted" },
	cancelled = { text = "Cancelled", color = "yellow" },
}

local function info(label, value, color)
	return {
		type = "segments",
		items = {
			{
				text = "  " .. string.format(
					"%-22s",
					label
				),
				color = "muted",
			},
			{
				text = tostring(value),
				color = color or "cyan",
			},
		},
	}
end

local function append_message(components, message, color)
	for _, line in ipairs(vim.split(
		tostring(message),
		"\n",
		{ plain = true }
	)) do
		components[#components + 1] = {
			type = "text",
			text = "  " .. line,
			color = color,
		}
	end
end

local function interface_names(task)
	local names = {}

	for _, entry in ipairs(task.options.entries) do
		names[#names + 1] = entry.name
	end

	return table.concat(names, ", ")
end

local function duration(task)
	if not task.started_at then
		return "-"
	end

	return string.format(
		"%.2f s",
		(
			(task.finished_at or vim.uv.hrtime())
			- task.started_at
		) / 1e9
	)
end

function M.components(state)
	local run = state.execution

	if not run then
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

	local status = statuses[run.status]

	local components = {
		{
			type = "heading",
			text = "GENERATION OVERVIEW",
		},
		{ type = "space" },

		info("Status", status.text, status.color),
		info("Tasks", #run.tasks),
		info("Completed", run.completed, "green"),
		info("Failed", run.failed, "red"),
		info("Blocked", run.blocked, "red"),
		info("Skipped", run.skipped, "muted"),
		info(
			"Duration",
			string.format("%.2f s", run:duration())
		),
		info(
			"Progress",
			string.format("%.0f%%", run:progress() * 100)
		),

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		{
			type = "heading",
			text = "GENERATION TASKS",
		},
		{ type = "space" },

		{
			type = "table",
			id = "mockgen_execution",

			rows = run.tasks,

			row_id = function(task)
				return task.id
			end,

			row_separators = true,

			columns = {
				{
					key = "interfaces",
					label = "INTERFACE",
					flex = 2,
					value = interface_names,
				},
				{
					key = "destination",
					label = "DESTINATION",
					flex = 3,
					value = function(task)
						return task.options.destination
					end,
				},
				{
					key = "status",
					label = "STATUS",
					width = 13,

					value = function(task)
						return statuses[task.status].text
					end,

					color = function(_, task)
						return statuses[task.status].color
					end,
				},
				{
					key = "duration",
					label = "TIME",
					width = 10,
					align = "right",
					value = duration,
				},
			},
		},
	}

	if run.blocked > 0 then
		local summary = {
			{
				type = "heading",
				text = "BLOCKED TASKS",
			},
			{ type = "space" },
		}

		for _, task in ipairs(run.tasks) do
			if task.status == "blocked" then
				append_message(
					summary,
					interface_names(task),
					"cyan"
				)

				for _, diagnostic in ipairs(
					task.diagnostics or {}
				) do
					if diagnostic.severity == "error" then
						append_message(
							summary,
							diagnostic.message,
							"red"
						)

						if diagnostic.recommendation then
							append_message(
								summary,
								diagnostic.recommendation,
								"cyan"
							)
						end
					end
				end
			end
		end

		vim.list_extend(summary, {
			{ type = "space" },
			{ type = "separator" },
			{ type = "space" },
		})

		local position = 1

		for index, component in ipairs(components) do
			if component.type == "heading"
				and component.text == "GENERATION TASKS" then
				position = index
				break
			end
		end

		for index = #summary, 1, -1 do
			table.insert(
				components,
				position,
				summary[index]
			)
		end
	end

	if run.stop_requested and run:is_running() then
		append_message(
			components,
			"Stopping after current task...",
			"yellow"
		)
	end

	if run.validation
		and #run.validation.diagnostics > 0 then
		vim.list_extend(components, {
			{ type = "space" },
			{ type = "separator" },
			{ type = "space" },
			{
				type = "heading",
				text = "VALIDATION DIAGNOSTICS",
			},
		})

		for _, diagnostic in ipairs(
			run.validation.diagnostics
		) do
			append_message(
				components,
				diagnostic.message,
				diagnostic.severity == "error"
				and "red" or "yellow"
			)

			if diagnostic.recommendation then
				append_message(
					components,
					diagnostic.recommendation,
					"cyan"
				)
			end
		end
	end

	if run.failed > 0 then
		vim.list_extend(components, {
			{ type = "space" },
			{ type = "separator" },
			{ type = "space" },
			{
				type = "heading",
				text = "GENERATION ERRORS",
			},
		})

		for _, task in ipairs(run.tasks) do
			if task.error then
				append_message(
					components,
					interface_names(task),
					"cyan"
				)

				append_message(
					components,
					task.error,
					"red"
				)

				components[#components + 1] = {
					type = "space",
				}
			end
		end
	end

	return components
end

function M.tab(state, callbacks)
	return {
		id = "execution",
		label = "Execution",
		navigation = "selectable",

		components = function()
			return M.components(state)
		end,

		actions = {
			o = {
				target = "selected",
				handler = callbacks.open_generated,
			},
			r = {
				handler = callbacks.regenerate,
			},
			x = {
				handler = callbacks.stop_generation,
			},
		},

		footer = function()
			return "o Open file | r Retry failed"
				.. " | x Stop | C Settings | q Close"
		end,
	}
end

return M
