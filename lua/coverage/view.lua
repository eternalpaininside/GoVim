local model = require("coverage.statistics")
local ui = require("core.ui")
local functional = require("core.ui.functional")
local config = require("coverage.config").statistics

local get_children = model.children
local matches_filter = model.matches_filter
local compare = model.compare_entries

local M = {}

local sort_modes = {
	{ label = "Name",                 value = "name" },
	{ label = "Coverage ascending",   value = "coverage_asc" },
	{ label = "Coverage descending",  value = "coverage_desc" },
	{ label = "Statements",           value = "statements" },
	{ label = "Uncovered statements", value = "uncovered" },
}

local filter_modes = {
	{ label = "All",                 value = "all" },
	{ label = "Incomplete coverage", value = "incomplete" },
	{ label = "Fully covered",       value = "covered" },
	{ label = "Not covered",         value = "uncovered" },
}

local function coverage_color(stats)
	if stats.statements == 0 then
		return "muted"
	elseif stats.percent >= config.high_threshold then
		return "green"
	elseif stats.percent >= config.medium_threshold then
		return "yellow"
	end

	return "red"
end

local function format_percent(stats)
	if stats.statements == 0 then
		return "N/A"
	end

	return string.format(
		"%." .. config.precision .. "f%%",
		stats.percent
	)
end

local function source(item, state)
    local location, err = model.source_location(item, state.report, state.node)
    if err then vim.notify(err, vim.log.levels.WARN) end
    return location
end
local function summary_components()
    local function project(state) return state.node.kind == "project" end
    return {
        { type = "heading", text = "GO COVERAGE REPORT" },
        { type = "breadcrumb" },
        { type = "space" },
        { type = "text", text = function(state) return "  Coverage: " .. format_percent(state.node.stats) end,
            color = function(state) return coverage_color(state.node.stats) end },
        { type = "text", text = function(state)
            local stats = state.node.stats
            return string.format("  Statements: %d    Covered: %d    Uncovered: %d", stats.statements, stats.covered, stats.uncovered)
        end },
        { type = "progress", visible = function() return config.show_progress_bar end,
            value = function(state) return state.node.stats.percent end,
            filled = "━", empty = "─", color = function(state) return coverage_color(state.node.stats) end },
        { type = "space" },
        { type = "text", visible = project, text = function(state)
            local c = state.report.counts
            return string.format("  Packages: %d    Files: %d    Functions: %d    Methods: %d", c.packages, c.files, c.functions, c.methods)
        end },
        { type = "text", visible = project, color = "muted", text = function(state) return "  Scope: " .. (state.report.scope or "project") end },
        { type = "text", color = "yellow", visible = function(state)
            local c = state.report.counts
            return project(state) and (c.stale_files > 0 or c.unavailable_files > 0)
        end, text = function(state)
            local c = state.report.counts
            return string.format("  Stale files: %d    Unavailable: %d", c.stale_files, c.unavailable_files)
        end },
        { type = "text", color = "yellow", text = "  Source modified. Run coverage again.", visible = function(state) return not not state.node.stale end },
        { type = "text", color = "red", visible = function(state) return not not state.node.error end, text = function(state) return "  " .. state.node.error end },
        { type = "text", color = "yellow", visible = function(state)
            local stats = state.node.unassigned
            return stats ~= nil and stats.statements > 0
        end, text = function(state) return "  Unassigned statements: " .. state.node.unassigned.statements end },
        { type = "space" }, { type = "separator" },
    }
end

local function stat_column(key, label, color)
	return {
		key = key,
		label = label,
		width = 10,
		align = "right",
		color = color,

		value = function(row)
			return row.stats[key]
		end,
	}
end

local function coverage_table()
	return {
		type = "table",
		id = "coverage",

		rows = function(state)
			return get_children(state.node)
		end,

		row_id = function(row)
			return table.concat({
				row.kind or "",
				row.file or row.path or "",
				row.name or "",
				tostring(row.row or ""),
				tostring(row.col or ""),
			}, ":")
		end,

		columns = {
			{
				key = "name",
				flex = 1,

				label = function(state)
					local labels = {
						project = "PACKAGE",
						package = "FILE",
						file = "FUNCTION / METHOD",
					}

					return labels[state.node.kind] or "NAME"
				end,

				value = function(row)
					if row.stale then
						return row.name .. " [stale]"
					elseif row.error then
						return row.name .. " [unavailable]"
					end

					return row.name
				end,

				color = function(_, row)
					if row.stale or row.error then
						return "yellow"
					end

					return "text"
				end,
			},

			stat_column("statements", "STMTS", "text"),
			stat_column("covered", "COVERED", "green"),
			stat_column("uncovered", "UNCOVERED", "red"),

			{
				key = "coverage",
				label = "COVERAGE",
				width = 10,
				align = "right",

				value = function(row)
					return format_percent(row.stats)
				end,

				color = function(_, row)
					return coverage_color(row.stats)
				end,
			},
			{
				key = "progress",
				label = "",
				width = 14,

				visible = function(_, screen)
					return config.show_progress_bar
						and screen.window:size().width >= 100
				end,

				value = function(row)
					return functional.bar(
						row.stats.percent,
						100,
						14,
						"━",
						"─"
					)
				end,

				color = function(_, row)
					return coverage_color(row.stats)
				end,
			},
		},

		sortable = true,
		filterable = true,

		restrict_navigation = true,
		reset_selection = true,
		sort_direction = false,

		sort_modes = sort_modes,
		filter_modes = filter_modes,

		default_sort = {
			key = config.default_sort,
		},

		default_filter = config.default_filter,

		compare = compare,
		filter = matches_filter,



	}
end

function M.open(report)
    if not report then
        vim.notify("No coverage results", vim.log.levels.WARN, { title = "Go Coverage" })
        return
    end
    local components = summary_components()
    components[#components + 1] = coverage_table()
    components[#components + 1] = { type = "space" }
    components[#components + 1] = { type = "text", color = "muted", text = "  Enter: Open   BS: Back   s: Sort   f: Filter" }
    components[#components + 1] = { type = "text", color = "muted", text = "  o: Source     r: Run     q: Close" }
    return ui.explorer({
        title = " Go Coverage ", filetype = "go-coverage", width = 0.95,
        root = report, main_table = "coverage", state = { report = report }, components = components,
        tree = {
            leaf = function(row) return row.kind == "function" or row.kind == "method" end,
            open = function(row, state, screen) require("core.ui.source").open(source(row, state), screen) end,
        },
        commands = {
            o = { source = function(row, state, screen)
                return source(screen:row() or (state.node.kind == "file" and state.node), state)
            end },
            r = { close = true, run = function(_, state)
                require("coverage").run(state.report.scope or "project", function() require("coverage").summary() end)
            end },
        },
    })
end

return M
