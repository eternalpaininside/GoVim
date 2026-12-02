local M = {}

local statistics = require("go_tools.benchmark.statistics")
local charts = require("go_tools.benchmark.ui.charts")

local function number(value)
	if value == nil then
		return "-"
	end

	return string.format("%.6g", value)
end

local function compact(value)
	if value >= 1e9 then
		return string.format("%.1fB", value / 1e9)
	elseif value >= 1e6 then
		return string.format("%.1fM", value / 1e6)
	elseif value >= 1e3 then
		return string.format("%.1fK", value / 1e3)
	end

	return tostring(value)
end

local function count_keys(values)
	local count = 0

	for _ in pairs(values) do
		count = count + 1
	end

	return count
end

local function metric_value(name, field)
	return function(row)
		local metric = row.metrics[name]

		return metric and metric[field]
	end
end

local function summary_cards(results, rows)
	local benchmarks = {}
	local cpus = {}
	local iterations = 0

	for _, row in ipairs(rows) do
		benchmarks[row.benchmark] = true
		cpus[row.cpu] = true

		iterations = iterations + row.iterations
	end

	return {
		type = "cards",
		columns = 4,
		large = true,

		items = {
			{
				label = "Benchmarks",
				value = count_keys(benchmarks),
				color = "cyan",
			},
			{
				label = "Measurements",
				value = #results,
				color = "blue",
			},
			{
				label = "CPU configurations",
				value = count_keys(cpus),
				color = "purple",
			},
			{
				label = "Total iterations",
				value = compact(iterations),
				color = "green",
			},
		},
	}
end

local function summary_table(rows)
	return {
		type = "table",
		id = "benchmark_summary",

		rows = rows,
		row_id = "id",
		row_separators = true,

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
				align = "center",
				color = "purple",
			},
			{
				key = "runs",
				label = "RUNS",
				width = 6,
				align = "center",
				color = "cyan",
			},
			{
				key = "avg_ns",
				label = "AVG NS/OP",
				width = 12,
				align = "center",

				value = metric_value("ns/op", "avg"),
				format = number,
			},
			{
				key = "min_ns",
				label = "MIN",
				width = 10,
				align = "center",
				color = "green",

				value = metric_value("ns/op", "min"),
				format = number,
			},
			{
				key = "max_ns",
				label = "MAX",
				width = 10,
				align = "center",
				color = "yellow",

				value = metric_value("ns/op", "max"),
				format = number,
			},
			{
				key = "avg_bytes",
				label = "B/OP",
				width = 12,
				align = "center",

				value = metric_value("B/op", "avg"),
				format = number,
			},
			{
				key = "avg_allocations",
				label = "ALLOCS/OP",
				width = 12,
				align = "center",

				value = metric_value(
					"allocs/op", "avg"
				),
				format = number,
			},
		},
	}
end

local function scaling_table(rows)
	return {
		type = "table",
		id = "benchmark_scaling",

		rows = rows,
		row_id = "id",
		row_separators = true,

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
				align = "center",
				color = "purple",
			},
			{
				key = "avg",
				label = "AVG NS/OP",
				width = 12,
				align = "center",
				format = number,
			},
			{
				key = "stddev",
				label = "STDDEV",
				width = 12,
				align = "center",
				format = number,
			},
			{
				key = "cv",
				label = "CV",
				width = 10,
				align = "center",

				format = function(value)
					return value
						and string.format("%.2f%%", value)
						or "-"
				end,
			},
			{
				key = "reduction",
				label = "REDUCTION",
				width = 12,
				align = "center",

				format = function(value)
					return string.format("%+.2f%%", value)
				end,

				color = function(value)
					if value > 0 then
						return "green"
					elseif value < 0 then
						return "red"
					end

					return "muted"
				end,
			},
			{
				key = "speedup",
				label = "SPEEDUP",
				width = 10,
				align = "center",

				format = function(value)
					return string.format("%.3fx", value)
				end,
			},
		},
	}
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
	})
end

function M.components(state)
	local results = state.run.parser.results
	local rows = statistics.aggregate(results)

	local components = {
		{ type = "space" },

		summary_cards(results, rows),

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		{
			type = "heading",
			text = "BENCHMARK SUMMARY",
		},
	}

	if #rows > 0 then
		components[#components + 1] =
			summary_table(rows)
	else
		components[#components + 1] = {
			type = "text",
			text = state.run.session:is_running()
				and "  Waiting for measurements..."
				or "  No benchmark measurements",

			color = "muted",
		}
	end

	local scaling = statistics.scaling(rows)

	if #scaling > 0 then
		section(components, "PERFORMANCE SCALING")

		components[#components + 1] =
			scaling_table(scaling)
	end

	local performance = charts.performance(rows)

	if #performance > 0 then
		section(components, "CPU PERFORMANCE (NS/OP)")

		vim.list_extend(components, performance)
	end

	return components
end

function M.tab(state)
	return {
		id = "overview",
		label = "Overview",
		navigation = "free",

		components = function()
			return M.components(state)
		end,

		footer = function()
			return "C Settings | q Close"
		end,
	}
end

return M
