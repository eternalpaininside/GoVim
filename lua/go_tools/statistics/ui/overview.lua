local M = {}

local language_colors = {
	Go = "cyan",
	Lua = "blue",
	SQL = "yellow",
	YAML = "purple",
	JSON = "green",
	Python = "yellow",
	JavaScript = "yellow",
	TypeScript = "blue",
	Markdown = "muted",
}

local fallback_colors = {
	"red",
	"green",
	"purple",
	"blue",
	"yellow",
}

local function percent(value)
	return string.format("%.2f%%", value or 0)
end

local function decimal(value)
	return string.format("%.2f", value or 0)
end

local function heading(text)
	return {
		type = "heading",
		text = text,
	}
end

local function metric(label, value, color)
	return {
		type = "segments",
		items = {
			{
				text = "  " .. label .. ": ",
				color = "muted",
			},
			{
				text = tostring(value or "N/A"),
				color = color or "text",
			},
		},
	}
end

local function cards(items, columns, large)
	local result = {}

	for _, item in ipairs(items) do
		result[#result + 1] = {
			label = item[1],
			value = item[2] == nil and "N/A" or item[2],
			color = item[3] or "text",
		}
	end

	return {
		type = "cards",
		columns = columns or 3,
		large = large or false,
		items = result,
	}
end

local function languages(entries)
	local items = {}

	for index, entry in ipairs(entries or {}) do
		items[#items + 1] = {
			label = entry.name,
			value = entry.lines or 0,

			color = language_colors[entry.name]
				or fallback_colors[
				(index - 1) % #fallback_colors + 1
				],
		}
	end

	table.sort(items, function(a, b)
		if a.value == b.value then
			return a.label < b.label
		end

		return a.value > b.value
	end)

	return {
		type = "distribution",
		mode = "stacked",
		legeng_columns = 4,
		items = items,

		format = function(_, ratio)
			return percent(ratio)
		end,
	}
end

local function limit(entries, count)
	local result = {}

	for index = 1, math.min(count, #entries) do
		result[#result + 1] = entries[index]
	end

	return result
end

local function largest_files(data, callbacks, context)
	return {
		type = "table",
		id = "largest_files",
		title = "LARGEST FILES",

		rows = limit(data.largest_files or {}, 10),
		show_status = false,

		columns = {
			{
				key = "path",
				label = "FILE",
				flex = 1,
			},
			{
				key = "code",
				label = "CODE",
				width = 12,
				align = "right",
				color = "cyan",
			},
			{
				key = "lines",
				label = "TOTAL",
				width = 12,
				align = "right",
				color = "muted",
			},
		},

		row_id = function(file)
			return file.path
		end,

		on_select = function(file)
			if callbacks.jump then
				callbacks.jump(file.path, 1, 0, context)
			end
		end,
	}
end

local function complex_functions(data, callbacks, context)
	return {
		type = "table",
		id = "complex_functions",
		title = "MOST COMPLEX FUNCTIONS",

		rows = limit(data.complex_functions or {}, 10),
		show_status = false,

		columns = {
			{
				key = "name",
				label = "FUNCTION",
				flex = 1,
			},
			{
				key = "path",
				label = "LOCATION",
				flex = 1,

				value = function(symbol)
					return symbol.path
						.. ":" .. symbol.row
				end,
			},
			{
				key = "complexity",
				label = "CC",
				width = 8,
				align = "right",
				color = "yellow",
			},
			{
				key = "length",
				label = "LENGTH",
				width = 10,
				align = "right",
				color = "cyan",
			},
		},

		row_id = function(symbol)
			return symbol.path
				.. ":" .. symbol.row
				.. ":" .. (symbol.col or 0)
		end,

		on_select = function(symbol)
			if callbacks.jump then
				callbacks.jump(
					symbol.path,
					symbol.row,
					symbol.col,
					context
				)
			end
		end,
	}
end

function M.components(context, callbacks)
	local data = context.data

	if not data then
		return {
			{
				type = "text",
				text = "  No statistics available",
				color = "muted",
			},
		}
	end

	callbacks = callbacks or {}

	local totals = data.totals
	local report = data.report or {}

	local components = {
		heading("PROJECT OVERVIEW"),

		metric(
			"Project",
			vim.fs.basename(data.root),
			"blue"
		),

		metric(
			"Analyzed",
			data.timestamp and os.date(
				"%d.%m.%Y %H:%M:%S",
				data.timestamp
			)
		),

		{ type = "space" },

		cards({
			{ "Total lines",   totals.lines,    "cyan" },
			{ "Code lines",    totals.code,     "blue" },
			{ "Comment lines", totals.comments, "green" },
			{ "Blank lines",   totals.blank,    "muted" },
			{ "Files",         totals.files,    "purple" },
			{ "Packages",      totals.packages, "purple" },
		}, 3, true),

		metric("Directories", totals.directories),

		metric(
			"Source size",
			string.format(
				"%.2f KiB",
				(totals.size or 0) / 1024
			)
		),

		{ type = "space" },

		heading("LANGUAGE DISTRIBUTION"),

		languages(data.languages),

		{ type = "space" },

		heading("GO DECLARATIONS"),

		cards({
			{ "Functions",   totals.functions },
			{ "Methods",     totals.methods },
			{ "Structs",     totals.structs },
			{ "Interfaces",  totals.interfaces },
			{ "Other types", totals.types },
			{ "Constants",   totals.constants },
			{ "Variables",   totals.variables },
			{ "Tests",       totals.tests,      "green" },
			{ "Benchmarks",  totals.benchmarks, "green" },
			{ "Fuzz tests",  totals.fuzz_tests, "green" },
		}, 3),

		{ type = "space" },

		heading("CODE METRICS"),

		cards({
			{
				"Average complexity",
				decimal(totals.average_complexity),
				"yellow",
			},
			{
				"Maximum complexity",
				totals.max_complexity,
				"yellow",
			},
			{
				"Average function length",
				decimal(totals.average_function_length),
			},
			{
				"Maximum function length",
				totals.max_function_length,
			},
			{
				"Comment ratio",
				percent(totals.comment_ratio),
				"green",
			},
			{
				"Test-to-code ratio",
				totals.test_ratio_available
				and percent(totals.test_ratio)
				or "N/A",
				"purple",
			},
		}, 3),
	}

	local function add(component)
		components[#components + 1] = component
	end

	if data.dependencies then
		add({ type = "space" })
		add(heading("DEPENDENCIES"))

		add(cards({
			{ "Direct",   data.dependencies.direct },
			{ "Indirect", data.dependencies.indirect },
			{ "Total",    data.dependencies.total },
		}, 3))
	end

	if data.git then
		add({ type = "space" })
		add(heading("GIT STATISTICS"))

		add(cards({
			{ "Commits", data.git.commits },
			{ "Authors", data.git.authors },
			{
				"Working tree",
				data.git.dirty == nil and "N/A"
				or data.git.dirty and "Modified"
				or "Clean",

				data.git.dirty == nil and "muted"
				or data.git.dirty and "yellow"
				or "green",
			},
		}, 3))

		add(metric("Branch", data.git.branch, "purple"))
		add(metric("Commit", data.git.commit))
	end

	add({ type = "space" })
	add(largest_files(data, callbacks, context))

	add({ type = "space" })
	add(complex_functions(data, callbacks, context))

	add({ type = "space" })
	add(heading("ANALYSIS INFORMATION"))

	add(cards({
		{ "Analyzed files", report.scanned or 0 },
		{ "Cached files",   report.cached or 0,     "green" },
		{ "Skipped files",  report.skipped or 0 },
		{ "Unparsed files", #(data.unparsed or {}), "yellow" },
		{ "Errors",         #(report.errors or {}), "red" },
	}, 3))

	for _, failure in ipairs(report.errors or {}) do
		add({
			type = "text",
			text = "  " .. failure.path
				.. ": " .. failure.message,
			color = "red",
		})
	end

	return components
end

function M.tab(result, callbacks)
	return {
		id = "overview",
		label = "Overview",
		navigation = "free",

		data = {
			load = function()
				if type(result) == "function" then
					return result()
				end

				return result
			end,
		},

		components = function(context)
			return M.components(context, callbacks)
		end,

		footer = "Tab Switch | Enter Open | S Save"
			.. " | n Rename | D Delete | c Compare"
			.. " | s Sort | d Direction | f Filter"
			.. " | r Refresh | q Close",
	}
end

return M
