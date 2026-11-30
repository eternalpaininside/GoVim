local M = {}
local model = require("go_tools.statistics.comparison")
local valid_metric, delta = model.valid_metric, model.delta

local ui = require("go_tools.statistics.ui")
local comparison = require("go_tools.statistics.comparison")

local tabs = {
	"Overview",
	"Packages",
	"Files",
	"Languages",
}

local metrics = {
	{
		key = "code",
		label = "Code lines",
		description = "Source lines excluding comments and blanks",
	},
	{
		key = "lines",
		label = "Total lines",
		description = "All physical lines",
	},
	{
		key = "comments",
		label = "Comment lines",
		description = "Lines containing comments",
	},
	{
		key = "blank",
		label = "Blank lines",
		description = "Empty and whitespace-only lines",
	},
	{
		key = "functions",
		label = "Functions",
		description = "Declared Go functions",
	},
	{
		key = "methods",
		label = "Methods",
		description = "Functions with receivers",
	},
	{
		key = "structs",
		label = "Structs",
		description = "Declared structure types",
	},
	{
		key = "interfaces",
		label = "Interfaces",
		description = "Declared interface types",
	},
	{
		key = "complexity",
		label = "Cyclomatic complexity",
		description = "Sum of function complexity values",
	},
	{
		key = "size",
		label = "Source size",
		description = "Source file size in bytes",
	},
}

local sorts = {
	{
		key = "name",
		label = "Name",
		description = "Alphabetical order",
	},
	{
		key = "before",
		label = "Base value",
		description = "Value in the base snapshot",
	},
	{
		key = "after",
		label = "Target value",
		description = "Value in the target snapshot",
	},
	{
		key = "delta",
		label = "Absolute change",
		description = "Target minus base",
	},
	{
		key = "absolute",
		label = "Magnitude of change",
		description = "Largest changes regardless of sign",
	},
	{
		key = "percent",
		label = "Relative change",
		description = "Percentage change from the base",
	},
}

local summary_metrics = {
	{ "Code lines",  "code" },
	{ "Total lines", "lines" },
	{ "Files",       "files" },
	{ "Packages",    "packages" },
	{ "Functions",   "functions" },
	{ "Methods",     "methods" },
}

local structure_metrics = {
	{ "Functions",   "functions" },
	{ "Methods",     "methods" },
	{ "Structs",     "structs" },
	{ "Interfaces",  "interfaces" },
	{ "Other types", "types" },
	{ "Constants",   "constants" },
	{ "Variables",   "variables" },
	{ "Tests",       "tests" },
	{ "Benchmarks",  "benchmarks" },
	{ "Fuzz tests",  "fuzz_tests" },
}

local quality_metrics = {
	{ "Total complexity",        "complexity" },
	{ "Average complexity",      "average_complexity" },
	{ "Maximum complexity",      "max_complexity" },
	{ "Average function length", "average_function_length" },
	{ "Maximum function length", "max_function_length" },
	{ "Comment ratio (%)",       "comment_ratio" },
	{ "Test-to-code ratio (%)",  "test_ratio" },
}

local function get_label(items, key)
	for _, item in ipairs(items) do
		if item.key == key then
			return item.label
		end
	end

	return key
end

local function get_name(snapshot)
	return snapshot.snapshot_name
		or snapshot.name
		or "Project snapshot"
end

local function get_date(snapshot)
	if not snapshot.timestamp then
		return "Unknown date"
	end

	return os.date(
		"%Y-%m-%d %H:%M:%S",
		snapshot.timestamp
	)
end

local function get_commit(snapshot)
	if not snapshot.git then
		return "No Git information"
	end

	local branch = snapshot.git.branch or "Unknown branch"
	local commit = snapshot.git.commit or "Unknown commit"

	return branch .. " · " .. commit:sub(1, 10)
end

function M.open(before, after)
	local state = {
		tab = 1,
		metric = "code",
		sort = "delta",
		descending = true,
		changed_only = false,
		expanded = {},
		document = nil,
		data = comparison.build(before, after),
	}

    local function jump(path, screen)
        if not path or path == "" then return end
        local root = state.data.after.root or state.data.before.root
        if root then require("core.ui").source({ path = path, root = root, error = "Source file is not available", screen = screen }) end
    end
    local function header()
        local base, target = state.data.before, state.data.after
        return {
            { type = "separator" },
            { type = "panels", items = {
                { lines = { { "BASE SNAPSHOT", "title" }, get_name(base), { get_date(base), "muted" }, { get_commit(base), "muted" } } },
                { color = "blue", lines = { { "TARGET SNAPSHOT", "cyan" }, get_name(target), { get_date(target), "muted" }, { get_commit(target), "muted" } } },
            } },
            { type = "segments", items = { { "  Comparing Base → Target", "muted" }, { "    [s] Swap snapshots", "blue" } } },
            { type = "separator" },
        }
    end
    local function overview()
        local cards, bars, quality = {}, {}, {}
        for _, item in ipairs(summary_metrics) do
            local metric = state.data.totals[item[2]]
            if valid_metric(metric) then cards[#cards + 1] = { item[1], metric.before, metric.after } end
        end
        for _, item in ipairs(structure_metrics) do
            local metric = state.data.totals[item[2]]
            if valid_metric(metric) and (metric.before ~= 0 or metric.after ~= 0) then
                bars[#bars + 1] = { type = "paired_bar", label = item[1], before = metric.before, after = metric.after }
            end
        end
        for _, item in ipairs(quality_metrics) do
            local metric = state.data.totals[item[2]]
            if valid_metric(metric) then quality[#quality + 1] = { name = item[1], before = metric.before, after = metric.after, change = delta(metric) } end
        end
        return {
            { type = "heading", text = "Changes summary" }, { type = "comparison_cards", items = cards },
            { type = "heading", text = "Code structure" },
            { type = "segments", items = { { "  ■ Base snapshot", "muted" }, { "    ■ Target snapshot", "blue" } } },
            { type = "space" }, { type = "group", items = bars },
            { type = "table", id = "quality", title = "Code quality", controls = false, row_id = "name", rows = quality,
                columns = {
                    { key = "name", label = "Metric", flex = 1 },
                    { key = "before", label = "Base", width = 12, align = "right", format = "number", color = "muted" },
                    { key = "after", label = "Target", width = 12, align = "right", format = "number" },
                    { key = "change", label = "Change", width = 14, align = "right", format = ui.delta, color = ui.change_color },
                } },
            { type = "lines", color = "muted", items = { "", "  Green = increase · Red = decrease", "  Changes do not indicate code quality by themselves." } },
        }
    end

    local function details()
        local entries = model.select_entries(vim.tbl_extend("force", {}, state, { category = tabs[state.tab]:lower() }))
        local function metric(entry) return entry.metrics[state.metric] end
        local function change(entry) return delta(metric(entry)) end
        local component = { type = "table", id = "comparison:" .. state.tab, row_id = "name", rows = entries,
            controls = false, expandable = true,
            on_open = function(entry, screen) if entry and state.tab == 3 then jump(entry.path or entry.name, screen) end end,
            columns = {
                { key = "name", label = "Name", flex = 1, color = "blue" },
                { key = "before", label = "Base", width = 11, align = "right", format = "number", color = "muted", value = function(e) return metric(e).before end },
                { key = "after", label = "Target", width = 11, align = "right", format = "number", value = function(e) return metric(e).after end },
                { key = "change", label = "Change", width = 11, align = "right", format = ui.delta, color = ui.change_color, value = change },
                { key = "percent", label = "Change %", width = 11, align = "right", format = ui.signed_percent,
                    value = function(e) local m = metric(e); return ui.change_percent(m.before, m.after) end,
                    color = function(_, e) return ui.change_color(change(e)) end },
                { key = "status", label = "Status", width = 11,
                    value = function(e) return e.status or (change(e) ~= 0 and "changed" or "unchanged") end,
                    color = function(status) return status == "added" and "green" or status == "removed" and "red" or status == "changed" and "blue" or "muted" end },
            },
            details = function(entry)
                local value = metric(entry)
                local rows = {}
                for _, item in ipairs(metrics) do
                    local m = entry.metrics[item.key]
                    if item.key ~= state.metric and valid_metric(m) then rows[#rows + 1] = { label = item.label, metric = m } end
                end
                return {
                    { type = "space" }, { type = "paired_bar", label = get_label(metrics, state.metric), before = value.before, after = value.after },
                    { type = "entries", items = rows, segments = function(row)
                        local m = row.metric
                        return { { "      " .. ui.fit(row.label, 25), "muted" },
                            { ui.fit(ui.number(m.before), 10, true), "muted" }, { " → ", "muted" },
                            { ui.fit(ui.number(m.after), 10, true), "text" }, { "   " },
                            { ui.delta(delta(m)), ui.change_color(delta(m)) } }
                    end },
                    { type = "space" }, { type = "separator" },
                }
            end,
        }
        return {
            { type = "heading", text = tabs[state.tab] },
            { type = "segments", items = { { "  Metric: ", "muted" }, { get_label(metrics, state.metric), "cyan" }, { "    [m] Change", "blue" } } },
            { type = "segments", items = { { "  Sort by: ", "muted" }, { get_label(sorts, state.sort), "cyan" },
                { state.descending and "  ↓ Descending" or "  ↑ Ascending", "yellow" }, { "    [S/d] Change", "blue" } } },
            { type = "segments", items = { { "  Filter: ", "muted" }, { state.changed_only and "Changed only" or "All entries", "text" }, { "    Entries: " .. #entries, "muted" } } },
            component,
            { type = "text", text = "  No entries matching the selected metric and filter", color = "muted", visible = #entries == 0 },
            { type = "lines", color = "muted", items = { "", "  Change = Target - Base", "  Change % = Change / Base × 100", "  N/A = percentage unavailable for a zero base" } },
        }
    end

    local function detailed(current) return current.tab ~= 1 end
    local function available_metrics()
        local entries = state.data[tabs[state.tab]:lower()] or {}
        local result = {}
        for _, item in ipairs(metrics) do
            for _, entry in ipairs(entries) do
                if entry.metrics and valid_metric(entry.metrics[item.key]) then result[#result + 1] = item; break end
            end
        end
        if #result == 0 then vim.notify("No comparison metrics available", vim.log.levels.WARN) end
        return result
    end
    local panes = {}
    for index, label in ipairs(tabs) do
        panes[index] = { label = label, components = index == 1 and overview or details,
            footer = index == 1 and "1-4 Tabs · Tab Switch · s Swap snapshots · q Close"
                or "1-4 Tabs · m Metric · S Sort · d Direction · f Filter · Enter Expand · o Source · s Swap · q Close" }
    end
    return require("core.ui").report({
        title = "Statistics Comparison", filetype = "project-statistics-comparison", state = state,
        tabs = panes, tab_style = { numbered = true }, header = header,
        commands = {
            m = { when = detailed, field = "metric", choices = available_metrics, prompt = "Comparison metric", picker = "choice" },
            S = { when = detailed, field = "sort", choices = sorts, prompt = "Sort comparison", picker = "choice" },
            d = { when = detailed, field = "descending", toggle = true },
            f = { when = detailed, field = "changed_only", toggle = true },
            s = { replace = function() return comparison.build(state.data.after, state.data.before) end, target = "data", refresh = true },
        },
    })
end

return M
