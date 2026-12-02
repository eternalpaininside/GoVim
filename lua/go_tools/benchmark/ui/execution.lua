local M = {}

local document = require("core.ui_v2.document")

local status_colors = {
	pending = "muted",
	running = "yellow",
	stopping = "yellow",
	completed = "green",
	cancelled = "muted",
	failed = "red",
}

local function heading(text)
	return {
		type = "heading",
		text = text,
	}
end

local function separator()
	return { type = "separator" }
end

local function metric(label, value, color)
	return {
		type = "segments",
		id = "metric:" .. label,

		items = {
			{
				text = "  "
					.. document.fit(label, 18)
					.. " : ",
				color = "muted",
			},
			{
				text = tostring(value or "N/A"),
				color = color or "text",
			},
		},
	}
end

local function space()
	return { type = "space" }
end

local function number(value)
	if value == nil then
		return "-"
	end

	return string.format("%.6g", value)
end

local function result_table(run)
	return {
		type = "table",
		id = "measurements",

		row_separators = true,
		rows = run.parser.results,
		row_id = "id",

		columns = {
			{
				key = "benchmark",
				label = "BENCHMARK",
				flex = 1,
			},
			{
				key = "cpu",
				label = "CPU",
				width = 6,
				align = "right",
				color = "purple",
			},
			{
				key = "repetition",
				label = "RUN",
				width = 8,
				align = "right",
				color = "cyan",

				format = function(value)
					return tostring(value)
						.. "/"
						.. tostring(run.settings.count)
				end,
			},
			{
				key = "iterations",
				label = "ITERATIONS",
				width = 14,
				align = "right",
			},
			{
				key = "ns",
				label = "NS/OP",
				width = 12,
				align = "right",
				value = function(row)
					return row.metrics["ns/op"]
				end,
				format = number,
			},
			{
				key = "bytes",
				label = "B/OP",
				width = 12,
				align = "right",
				value = function(row)
					return row.metrics["B/op"]
				end,
				format = number,
			},
			{
				key = "allocations",
				label = "ALLOCS/OP",
				width = 12,
				align = "right",
				value = function(row)
					return row.metrics["allocs/op"]
				end,
				format = number,
			},
		},
	}
end


local function log_color(line)
	local value = vim.trim(line)

	if value == "PASS"
		or value:match("^ok%s+") then
		return "green"
	end

	if value == "FAIL"
		or value:match("^FAIL%s+")
		or value:match("^--- FAIL:")
		or value:match("^panic:") then
		return "red"
	end

	if value:match("^Benchmark") then
		return "cyan"
	end

	if value:match("^%?%s+") then
		return "yellow"
	end

	return "text"
end

local function append_lines(
	components, lines, prefix, color
)
	for index, line in ipairs(lines) do
		components[#components + 1] = {
			type = "text",
			id = prefix .. ":" .. index,
			text = "  " .. line,

			color = type(color) == "function"
				and color(line)
				or color or "text",
		}
	end
end

function M.formatted(state)
	local run = state.run
	local session = run.session
	local metadata = run.parser.metadata

	local components = {
		heading("EXECUTION INFORMATION"),

		metric("Status", session.status,
			status_colors[session.status]),

		metric("Package", metadata.pkg or run.cwd),
		metric("Pattern", run.pattern, "cyan"),

		metric("Duration", run.settings.benchtime),
		metric("Repeat count", run.settings.count),

		metric("GOMAXPROCS",
			run.settings.cpu ~= ""
			and run.settings.cpu
			or "Default"),

		metric("Memory statistics",
			run.settings.benchmem
			and "Enabled"
			or "Disabled"),

		metric("Elapsed",
			string.format("%.2fs", session:elapsed())),

		space(),
		separator(),
		space(),

		heading("BENCHMARK MEASUREMENTS"),
	}

	if #run.parser.results > 0 then
		components[#components + 1] =
			result_table(run)
	else
		components[#components + 1] = {
			type = "text",
			text = session:is_running()
				and "  Waiting for measurements..."
				or "  No benchmark measurements",
			color = "muted",
		}
	end

	components[#components + 1] = space()
	components[#components + 1] = separator()
	components[#components + 1] = space()
	components[#components + 1] =
		heading("EXECUTION LOG")

	append_lines(
		components,
		run.parser.messages,
		"message",
		log_color
	)

	append_lines(
		components,
		session:get_lines("stderr"),
		"stderr",
		"red"
	)

	if session.error then
		components[#components + 1] =
			metric("Error", session.error, "red")
	end

	if not session:is_running()
		and session.status ~= "pending" then
		components[#components + 1] = space()
		components[#components + 1] = separator()
		components[#components + 1] = space()

		components[#components + 1] =
			metric("Exit code", session.code)

		components[#components + 1] =
			metric(
				"Result saved",
				run.saved and "Yes" or "No",
				run.saved and "green" or "muted"
			)

		if run.save_error then
			components[#components + 1] =
				metric("Save error",
					run.save_error, "red")
		end
	end

	return components
end

function M.raw(state)
	local session = state.run.session

	local components = {
		heading("COMMAND"),

		{
			type = "text",
			text = "  " .. table.concat(
				session.args, " "
			),
			color = "cyan",
		},

		space(),
		separator(),
		space(),

		heading("STDOUT"),
	}

	append_lines(
		components,
		vim.split(
			session:get_output("stdout"),
			"\n",
			{ plain = true }
		),
		"raw:stdout"
	)

	components[#components + 1] = space()
	components[#components + 1] = separator()
	components[#components + 1] = space()
	components[#components + 1] =
		heading("STDERR")

	append_lines(
		components,
		vim.split(
			session:get_output("stderr"),
			"\n",
			{ plain = true }
		),
		"raw:stderr",
		"red"
	)

	return components
end

function M.components(state)
	local components = {
		{
			type = "segments",
			id = "output_mode",

			items = {
				{
					text = "  Formatted  ",
					color = state.mode == "formatted"
						and "cyan" or "muted",
				},
				{
					text = " | ",
					color = "muted",
				},
				{
					text = "  Raw  ",
					color = state.mode == "raw"
						and "cyan" or "muted",
				},
			},
		},

		space(),
		separator(),
		space(),
	}

	local content = state.mode == "raw"
		and M.raw(state)
		or M.formatted(state)

	vim.list_extend(components, content)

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
			m = {
				handler = function(_, context)
					state.mode = state.mode == "formatted"
						and "raw"
						or "formatted"

					context.screen.window:set_wrap(
						state.mode == "formatted"
					)

					return true
				end,
			},
			x = {
				handler = callbacks.stop,
			},

			r = {
				handler = callbacks.rerun,
			},

			s = {
				handler = function()
					if state.run.session.status ~= "completed"
						or not state.run.saved then
						return false
					end

					require("go_tools.benchmark.benchstat").save()

					return false
				end,
			},
		},

		footer = function()
			local footer = "m Mode"

			if state.run.session.status == "running" then
				footer = footer .. " | x Stop"
			elseif state.run.session.status == "stopping" then
				footer = footer .. " | Stopping..."
			else
				footer = footer .. (
					state.run.session.status == "pending"
					and " | r Run"
					or " | r Rerun"
				)

				if state.run.session.status == "completed"
					and state.run.saved then
					footer = footer .. " | s Save"
				end
			end

			return footer
				.. " | C Settings | q Close"
		end,
	}
end

return M
