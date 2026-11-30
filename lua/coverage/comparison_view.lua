local model = require("coverage.comparison")
local get_value = model.value
local get_delta = model.delta
local metric_change = model.metric_change
local matches_filter = model.matches_filter
local get_entries = model.select_entries

local M = {}
local ui = require("core.ui")

local config = require("coverage.config")
local comparison = require("coverage.comparison")
local history = require("coverage.history")

local sort_modes = {
	{ name = "Name",                 value = "name" },
	{ name = "Largest improvement",  value = "improved" },
	{ name = "Largest regression",   value = "regressed" },
	{ name = "Largest change",       value = "absolute" },
	{ name = "Candidate descending", value = "highest" },
	{ name = "Candidate ascending",  value = "lowest" },
}

local filter_modes = {
	{ name = "All",         value = "all" },
	{ name = "Changed",     value = "changed" },
	{ name = "Improved",    value = "improved" },
	{ name = "Regressed",   value = "regressed" },
	{ name = "Added",       value = "added" },
	{ name = "Removed",     value = "removed" },
	{ name = "Unchanged",   value = "unchanged" },
	{ name = "Unavailable", value = "unavailable" },
}

local metrics = {
	{ name = "Coverage",             value = "percent" },
	{ name = "Statements",           value = "statements" },
	{ name = "Covered statements",   value = "covered" },
	{ name = "Uncovered statements", value = "uncovered" },
}

local function notify(message, level)
	vim.notify(
		message,
		level or vim.log.levels.INFO,
		{ title = "Coverage Comparison" }
	)
end

local snapshot_name = history.snapshot_name
local function format_value(value, metric)
	if value == nil then
		return "N/A"
	end

	if metric == "percent" then
		return string.format("%.2f%%", value)
	end

	return tostring(value)
end

local function format_delta(value, metric)
	if value == nil then
		return "N/A"
	end

	if math.abs(value) < 0.000001 then
		value = 0
	end

	if metric == "percent" then
		return string.format(
			"%+.2f pp",
			value
		)
	end

	return string.format("%+d", value)
end

local function delta_color(delta, metric)
	if delta == nil
		or math.abs(delta) < 0.000001 then
		return "muted"
	end

	if metric == "statements" then
		return "text"
	end

	if metric == "uncovered" then
		return delta < 0
			and "green"
			or "red"
	end

	return delta > 0
		and "green"
		or "red"
end

local function source(state, item)
    local location, err = comparison.source_location(state.comparison, state.node, item)
    if err then notify(err, vim.log.levels.WARN) end
    return location
end
function M.open(result)
    if not result then return end
    local state = {
        comparison = result, node = result.tree, stack = {},
        sort = config.comparison.default_sort, filter = config.comparison.default_filter,
        metric = config.comparison.default_metric,
    }
    local function columns(metric)
        return {
            { key = "name", label = "NAME", flex = 1, value = function(item)
                return (item.ambiguous and "? " or #(item.children or {}) > 0 and "› " or "  ") .. item.name
            end },
            { key = "old", label = "BASELINE", width = 14, align = "right",
                value = function(item) return get_value(item.stats.old, metric) end,
                format = function(value) return format_value(value, metric) end },
            { key = "new", label = "CANDIDATE", width = 14, align = "right",
                value = function(item) return get_value(item.stats.new, metric) end,
                format = function(value) return format_value(value, metric) end },
            { key = "delta", label = "DELTA", width = 14, align = "right",
                value = function(item) return get_delta(item, metric) end,
                format = function(value, item)
                    return item.status == "added" and "NEW" or item.status == "removed" and "DEL" or format_delta(value, metric)
                end,
                color = function(value, item)
                    return item.ambiguous and "yellow" or item.status == "added" and "green"
                        or item.status == "removed" and "red" or delta_color(value, metric)
                end },
        }
    end
    return ui.explorer({
        title = " Coverage Comparison ", filetype = "go-coverage-comparison", width = 0.95,
        state = state,
        components = {
            { type = "heading", text = "COVERAGE COMPARISON" },
            { type = "breadcrumb" },
            { type = "text", color = "muted", text = function() return "  Baseline: " .. snapshot_name(state.comparison.baseline) end },
            { type = "text", color = "muted", text = function() return "  Candidate: " .. snapshot_name(state.comparison.candidate) end },
            { type = "text", color = "muted", text = function() return "  Scope: " .. state.comparison.scope end },
            { type = "group", items = function()
                local items = {}
                for _, side in ipairs({ { "Baseline", "old", "title" }, { "Candidate", "new", "green" } }) do
                    local value = get_value(state.node.stats[side[2]], "percent")
                    items[#items + 1] = value and { type = "progress", label = side[1], value = value, color = side[3],
                        filled = "━", empty = "─", format = function(v) return string.format(" %.2f%%", v) end }
                        or { type = "text", text = "  " .. side[1] .. ": N/A", color = "muted" }
                end
                return items
            end },
            { type = "table", id = "metrics", controls = false, row_id = "value", rows = metrics,
                columns = function()
                    local cols = columns(state.metric)
                    cols[1].label = "METRIC"; cols[1].value = function(item) return item.name end
                    for index, side in ipairs({ "old", "new", "delta" }) do
                        cols[index + 1].value = function(item)
                            if side == "delta" then return get_delta(state.node, item.value) end
                            return get_value(state.node.stats[side], item.value)
                        end
                        cols[index + 1].format = function(value, item)
                            return side == "delta" and format_delta(value, item.value) or format_value(value, item.value)
                        end
                        cols[index + 1].color = side == "delta" and function(value, item) return delta_color(value, item.value) end or "text"
                    end
                    return cols
                end },
            { type = "text", text = "  Function comparison unavailable", color = "yellow", visible = function() return state.node.children_unavailable == true end },
            { type = "text", text = "  Ambiguous function match", color = "yellow", visible = function() return state.node.ambiguous == true end },
            { type = "lines", color = "muted", items = function()
                local lines = {}
                if state.node.kind == "project" then
                    for _, kind in ipairs({ "package", "file", "function", "method" }) do
                        local c = state.comparison.counts[kind]
                        lines[#lines + 1] = string.format("  %-10s Improved: %d  Regressed: %d  Added: %d  Removed: %d  Changed: %d  Unchanged: %d  N/A: %d",
                            kind, c.improved, c.regressed, c.added, c.removed, c.changed, c.unchanged, c.unavailable)
                    end
                end
                return lines
            end },
            { type = "text", color = "muted", text = function()
                return "  Sort: " .. state.sort .. "    Filter: " .. state.filter .. "    Metric: " .. state.metric
            end },
            { type = "table", id = "entries", controls = false, row_id = "key",
                rows = function() return get_entries(state) end,
                columns = function()
                    local cols = columns(state.metric)
                    cols[1].label = ({ project = "PACKAGE", package = "FILE", file = "FUNCTION / METHOD" })[state.node.kind] or "NAME"
                    return cols
                end,
                 },
        },
        footer = "Enter Open · BS Back · o Source · s Sort · f Filter · x Swap · m Metric · q Close",
        main_table = "entries", root = result.tree,
        tree = {
            leaf = function(row) return row.kind == "function" or row.kind == "method" end,
            open = function(row, current, screen) require("core.ui.source").open(source(current, row), screen) end,
        },
        commands = {
            o = { source = function(_, current, screen)
                return source(current, screen:row("entries") or (current.node.kind == "file" and current.node))
            end },
            s = { field = "sort", choices = sort_modes, reset = "entries" },
            f = { field = "filter", choices = filter_modes, reset = "entries" },
            m = { field = "metric", choices = metrics, reset = "entries", after = function(_, current)
                if current.metric == "statements" and (current.filter == "improved" or current.filter == "regressed") then current.filter = "all" end
            end },
            x = { refresh = true, reset = "entries", run = function(_, current)
                local updated, err = comparison.swap(current.comparison)
                if not updated then notify(err, vim.log.levels.ERROR); return false end
                current.comparison, current.node, current.stack = updated, updated.tree, {}
            end },
        },
    })
end

return M
