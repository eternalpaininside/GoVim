local ui = require("core.ui_v2")
local progress = require("core.ui_v2.components.progress")

local coverage = require("go_tools.coverage")
local provider = require("go_tools.coverage.provider")
local history = require("go_tools.coverage.history")
local config = require("go_tools.coverage.config")

local M = {}

local comparison_sessions = {}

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
	elseif stats.percent >= config.statistics.high_threshold then
		return "green"
	elseif stats.percent >= config.statistics.medium_threshold then
		return "yellow"
	end

	return "red"
end

local function format_percent(stats)
	if stats.statements == 0 then
		return "N/A"
	end

	return string.format(
		"%." .. config.statistics.precision .. "f%%",
		stats.percent
	)
end

local function matches_filter(item, filter)
	local stats = item.stats

	if filter == "all" then
		return true
	elseif stats.statements == 0 then
		return false
	elseif filter == "incomplete" then
		return stats.uncovered > 0
	elseif filter == "covered" then
		return stats.uncovered == 0
	elseif filter == "uncovered" then
		return stats.covered == 0
	end

	return true
end

local function compare(a, b, mode)
	local sa, sb = a.stats, b.stats

	if mode == "coverage_asc" then
		if sa.percent ~= sb.percent then
			return sa.percent < sb.percent
		end
	elseif mode == "coverage_desc" then
		if sa.percent ~= sb.percent then
			return sa.percent > sb.percent
		end
	elseif mode == "statements" then
		if sa.statements ~= sb.statements then
			return sa.statements > sb.statements
		end
	elseif mode == "uncovered" then
		if sa.uncovered ~= sb.uncovered then
			return sa.uncovered > sb.uncovered
		end
	end

	return a.name < b.name
end

local function notify(message)
	vim.notify(message, vim.log.levels.WARN, {
		title = "Go Coverage",
	})
end

local function open_source(item, context)
	if not item then
		return
	end

	if item.stale or item.error then
		notify("Source unavailable or outdated")
		return
	end

	local file = item.file or item.path

	if not file or vim.fn.filereadable(file) ~= 1 then
		notify("Source unavailable")
		return
	end

	if item.kind == "function" or item.kind == "method" then
		local profile_path = item.profile_path
			or context.current.profile_path

		if not profile_path
			or not history.is_fresh(
				context.data,
				profile_path
			) then
			notify("Coverage positions are outdated")
			return
		end
	end

	context.application:close()

	if vim.api.nvim_win_is_valid(context.source_win) then
		vim.api.nvim_set_current_win(context.source_win)
	end

	vim.cmd("edit " .. vim.fn.fnameescape(file))

	if item.row then
		local buf = vim.api.nvim_get_current_buf()

		local row = math.max(
			1,
			math.min(
				item.row,
				vim.api.nvim_buf_line_count(buf)
			)
		)

		local line = vim.api.nvim_buf_get_lines(
			buf,
			row - 1,
			row,
			false
		)[1] or ""

		local col = math.max(
			0,
			math.min(item.col or 0, #line)
		)

		vim.api.nvim_win_set_cursor(0, { row, col })
		vim.cmd("normal! zvzz")
	end
end

local function report_components(context)
	if not context.current then
		return {
			{
				type = "text",
				text = "  No coverage results. Press r to run.",
				color = "muted",
				selectable = true,
			},
		}
	end

	local node = context.current
	local stats = node.stats

	local settings = config.statistics

	local components = {
		{
			type = "heading",
			text = "GO COVERAGE REPORT",
		},
		{
			type = "text",
			color = "muted",

			bind = {
				text = {
					path = "breadcrumb",
					transform = function(value)
						return "  " .. value
					end,
				},
			},
		},
		{ type = "space" },
		{
			type = "cards",
			columns = 4,
			large = true,
			source = "current.stats",

			fields = {
				{
					key = "percent",
					label = "Coverage",

					format = function()
						return format_percent(stats)
					end,

					color = coverage_color(stats),
				},
				{
					key = "statements",
					label = "Statements",
					color = "cyan",
				},
				{
					key = "covered",
					label = "Covered",
					color = "green",
				},
				{
					key = "uncovered",
					label = "Uncovered",
					color = "red",
				},
			},
		},
		{ type = "space" },
	}

	local function add(component)
		components[#components + 1] = component
	end

	local function message(text, color)
		add({
			type = "text",
			text = "  " .. text,
			color = color or "muted",
		})
	end

	if settings.show_progress_bar
		and stats.statements > 0 then
		add({
			type = "progress",
			label = "Coverage",
			source = "current.stats.percent",
			maximum = 100,
			color = coverage_color(stats),

			format = function()
				return format_percent(stats)
			end,
		})
	end

	if node.kind == "project" then
		local counts = context.data.counts

		message(string.format(
			"Packages: %d    Files: %d    Functions: %d    Methods: %d",
			counts.packages,
			counts.files,
			counts.functions,
			counts.methods
		))

		message(
			"Scope: " .. (context.data.scope or "project")
		)

		if counts.stale_files > 0
			or counts.unavailable_files > 0 then
			message(string.format(
				"Stale files: %d    Unavailable: %d",
				counts.stale_files,
				counts.unavailable_files
			), "yellow")
		end
	end

	if node.stale then
		message(
			"Source modified. Run coverage again.",
			"yellow"
		)
	end

	if node.error then
		message(node.error, "red")
	end

	if node.unassigned
		and node.unassigned.statements > 0 then
		message(
			"Unassigned statements: "
			.. node.unassigned.statements,
			"yellow"
		)
	end

	add({ type = "space" })
	add({ type = "separator" })

	local labels = {
		project = "PACKAGE",
		package = "FILE",
		file = "FUNCTION / METHOD",
	}

	add({
		type = "table",
		id = "coverage",

		source = "children",
		hierarchical = true,

		sortable = true,
		filterable = true,
		reset_selection = true,

		sort_modes = sort_modes,
		filter_modes = filter_modes,

		sort = settings.default_sort,
		default_filter = settings.default_filter,

		compare = compare,
		filter = matches_filter,

		columns = {
			{
				key = "name",
				label = labels[node.kind] or "NAME",
				flex = 1,

				value = function(row)
					if row.stale then
						return row.name .. " [stale]"
					elseif row.error then
						return row.name .. " [unavailable]"
					end

					return row.name
				end,

				color = function(_, row)
					return (row.stale or row.error)
						and "yellow"
						or "text"
				end,
			},
			{
				key = "stats.statements",
				label = "STMTS",
				width = 10,
				align = "right",
			},
			{
				key = "stats.covered",
				label = "COVERED",
				width = 10,
				align = "right",
				color = "green",
			},
			{
				key = "stats.uncovered",
				label = "UNCOVERED",
				width = 10,
				align = "right",
				color = "red",
			},
			{
				key = "stats.percent",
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
					return settings.show_progress_bar
						and screen.window:size().width >= 100
				end,

				value = function(row)
					local filled, empty = progress.bar(
						row.stats.percent,
						100,
						14
					)

					return filled .. empty
				end,

				color = function(_, row)
					return coverage_color(row.stats)
				end,
			},
		},

		on_select = function(item)
			if item and (
					item.kind == "function"
					or item.kind == "method"
				) then
				open_source(item, context)
			end
		end,
	})

	return components
end

local function report_tab(root, report)
	return {
		id = "report",
		label = "Report",

		data = provider.report(root, report),

		footer = "Tab Switch | Enter Open | BS Back | s Sort | f Filter | o Source | r Run | q Close",

		components = report_components,

		actions = {
			o = {
				handler = function(context)
					local item = context.selected

					if not item
						and context.current
						and context.current.kind == "file" then
						item = context.current
					end

					open_source(item, context)
				end,
			},

			r = {
				handler = function(context)
					local scope = context.data
						and context.data.scope
						or "project"

					context.application:close()

					if vim.api.nvim_win_is_valid(
							context.source_win
						) then
						vim.api.nvim_set_current_win(
							context.source_win
						)
					end

					coverage.run(scope, function()
						coverage.summary()
					end)
				end,
			},
		},
	}
end

local comparison = require("go_tools.coverage.comparison")

local function snapshot_name(entry)
	if entry.name and entry.name ~= "" then
		return entry.name
	end
	return os.date("%d.%m.%Y %H:%M:%S", entry.created_at)
end

local history_sorts = {
	{ label = "Newest first",     value = "newest" },
	{ label = "Oldest first",     value = "oldest" },
	{ label = "Highest coverage", value = "highest" },
	{ label = "Lowest coverage",  value = "lowest" },
	{ label = "Name",             value = "name" },
}
local history_filters = {
	{ label = "All",             value = "all" },
	{ label = "Project",         value = "project" },
	{ label = "Package",         value = "package" },
	{ label = "Named snapshots", value = "named" },
}

local function history_compare(a, b, mode)
	if mode == "highest" or mode == "lowest" then
		if a.stats.percent ~= b.stats.percent then
			if mode == "highest" then
				return a.stats.percent > b.stats.percent
			end
			return a.stats.percent < b.stats.percent
		end
	elseif mode == "name" and snapshot_name(a) ~= snapshot_name(b) then
		return snapshot_name(a) < snapshot_name(b)
	end
	if a.saved_at ~= b.saved_at then
		if mode == "oldest" then return a.saved_at < b.saved_at end
		return a.saved_at > b.saved_at
	end
	if mode == "oldest" then return a.id < b.id end
	return a.id > b.id
end

local function build_history_points(entries, latest)
	local points = {}

	if not latest then
		return points
	end

	for _, entry in ipairs(entries) do
		if entry.scope == "project"
			and entry.module == latest.module
			and entry.root == latest.root
			and entry.stats.statements > 0 then
			points[#points + 1] = {
				value = entry.stats.percent,

				label = os.date(
					"%d.%m %H:%M",
					entry.saved_at
				),
			}
		end
	end

	return points
end

local function history_components(context, session)
	local entries = context.data or {}
	local chronological = vim.list_extend({}, entries)
	table.sort(chronological, function(a, b)
		return history_compare(a, b, "oldest")
	end)
	local previous, deltas = {}, {}
	local latest, best
	for _, entry in ipairs(chronological) do
		-- Never compare deltas across modules, scopes or package directories.
		local key = table.concat({ entry.root, entry.module or "",
			entry.scope or "project", entry.scope == "package" and entry.cwd or "" }, "\0")
		local older = previous[key]
		if older and older.stats.statements > 0 and entry.stats.statements > 0 then
			deltas[entry.id] = entry.stats.percent - older.stats.percent
		end
		previous[key] = entry
		if entry.scope == "project" then
			latest = entry
			if entry.stats.statements > 0 and (not best or entry.stats.percent > best.stats.percent) then
				best = entry
			end
		end
	end

	local points = build_history_points(
		chronological,
		latest
	)

	local change

	if #points >= 2 then
		change = points[#points].value
			- points[1].value
	end

	local active = coverage.get_result(context.root)
	return {
		{ type = "heading", text = "COVERAGE HISTORY" },
		{ type = "text",    text = "  Project: " .. (context.root and vim.fs.basename(context.root) or "N/A"), color = "muted" },
		{
			type = "cards",
			columns = 4,
			large = true,

			items = {
				{
					label = "Snapshots",
					value = #entries,
					color = "cyan",
				},
				{
					label = "Latest project",

					value = latest
						and format_percent(latest.stats)
						or "N/A",

					color = latest
						and coverage_color(latest.stats)
						or "muted",
				},
				{
					label = "Best project",

					value = best
						and format_percent(best.stats)
						or "N/A",

					color = "green",
				},
				{
					label = "Coverage change",

					value = change
						and string.format("%+.2f", change)
						or "N/A",

					description = "Percentage points",

					color = not change and "muted"
						or change > 0 and "green"
						or change < 0 and "red"
						or "muted",
				},
			},
		},
		{ type = "space" },

		#points >= 2 and {
			type = "chart",
			title = "COVERAGE TREND",

			points = points,

			height = 8,
			color = "cyan",

			min = 0,
			max = 100,

			format = function(value)
				return string.format("%.2f%%", value)
			end,
		} or {
			type = "text",

			text = "  At least two project snapshots are required",
			color = "muted",
		},

		{ type = "space" },

		{
			type = "heading",
			text = "SAVED SNAPSHOTS",
		}, {
		type = "table",
		id = "snapshots",
		source = "data",
		sortable = true,
		filterable = true,
		reset_selection = true,
		sort = "newest",
		default_filter = "all",
		sort_modes = history_sorts,
		filter_modes = history_filters,
		compare = history_compare,
		filter = function(entry, mode)
			if mode == "all" then return true end
			if mode == "named" then return entry.name ~= nil and entry.name ~= "" end
			return entry.scope == mode
		end,
		columns = {
			{
				key = "name",
				label = "SNAPSHOT",
				flex = 1,
				value = function(entry)
					return (active and active.history_id == entry.id and "● " or "  ") .. snapshot_name(entry)
				end,
				color = function(_, entry) return active and active.history_id == entry.id and "green" or "text" end
			},
			{ key = "scope",            label = "SCOPE",   width = 10 },
			{ key = "stats.statements", label = "STMTS",   width = 10, align = "right" },
			{ key = "stats.covered",    label = "COVERED", width = 10, align = "right", color = "green" },
			{
				key = "stats.percent",
				label = "COVERAGE",
				width = 12,
				align = "right",
				value = function(entry) return format_percent(entry.stats) end,
				color = function(_, entry) return coverage_color(entry.stats) end
			},
			{
				key = "delta",
				label = "DELTA",
				width = 12,
				align = "right",
				value = function(entry)
					return deltas[entry.id] and string.format("%+.2f pp", deltas[entry.id]) or
						"N/A"
				end,
				color = function(_, entry)
					local delta = deltas[entry.id]
					if not delta or math.abs(delta) < 0.000001 then return "muted" end
					return delta > 0 and "green" or "red"
				end
			},
		},
		on_select = function(entry)
			if not entry then return end
			local report = coverage.load_history_report(entry)
			if not report then return end
			session.report = report
			-- load(false) resets hierarchy; the window and other tabs stay alive.
			context.application:load(context.application.tabs.report, false)
			context.application:switch("report")
		end,
	},
	}
end

local function history_tab(root, session)
	local function refresh_report(context)
		session.report = nil

		context.application:load(
			context.application.tabs.report,
			false
		)
	end

	return {
		id = "history",
		label = "History",

		data = provider.history(root),

		footer =
		"Tab Switch | Enter Open | a Activate | n Rename | d Delete | D Clear | s Sort | f Filter | r Refresh | q Close",

		components = function(context)
			return history_components(context, session)
		end,

		actions = {
			a = {
				target = "selected",
				refresh = true,

				handler = function(entry, context)
					local ok =
						coverage.activate_history_entry(entry)

					if ok then
						refresh_report(context)
					end

					return ok
				end,
			},

			n = {
				target = "selected",
				async = true,
				refresh = true,

				handler = function(entry, context, done)
					vim.ui.input({
						prompt = "Snapshot name: ",
						default = entry.name or "",
					}, function(name)
						if name == nil
							or not context.application:valid() then
							done(false)
							return
						end

						local ok, err =
							history.rename(entry, name)

						if ok
							and session.report
							and session.report.history_id == entry.id then
							session.report.history_name = name
						end

						done(ok, err)
					end)
				end,
			},

			d = {
				target = "selected",
				confirm = "Delete selected snapshot?",
				refresh = true,

				handler = function(entry, context)
					local ok =
						coverage.delete_history_entry(entry)

					if not ok then
						return false
					end

					refresh_report(context)

					return true
				end,
			},

			D = {
				confirm = "Delete all coverage snapshots?",
				refresh = true,

				handler = function(context)
					coverage.clear_history(root)

					refresh_report(context)

					return true
				end,
			},
		},
	}
end

local comparison_sorts = {
	{ label = "Name",                 value = "name" },
	{ label = "Largest improvement",  value = "improved" },
	{ label = "Largest regression",   value = "regressed" },
	{ label = "Largest change",       value = "absolute" },
	{ label = "Candidate descending", value = "highest" },
	{ label = "Candidate ascending",  value = "lowest" },
}
local comparison_filters = {
	{ label = "All",         value = "all" },
	{ label = "Changed",     value = "changed" },
	{ label = "Improved",    value = "improved" },
	{ label = "Regressed",   value = "regressed" },
	{ label = "Added",       value = "added" },
	{ label = "Removed",     value = "removed" },
	{ label = "Unchanged",   value = "unchanged" },
	{ label = "Unavailable", value = "unavailable" },
}
local metrics = { "percent", "statements", "covered", "uncovered" }

local function metric_value(stats, metric)
	if not stats or (metric == "percent" and stats.statements == 0) then return nil end
	return stats[metric]
end

local function metric_delta(node, metric)
	local old, new = metric_value(node.stats.old, metric), metric_value(node.stats.new, metric)
	if old == nil or new == nil then return nil end
	return new - old
end

local function metric_change(node, metric)
	local delta = metric_delta(node, metric)
	if delta == nil then return nil end
	return metric == "uncovered" and -delta or delta
end

local function delta_color(delta, metric)
	if delta == nil or math.abs(delta) < 0.000001 then return "muted" end
	if metric == "statements" then return "text" end
	local improvement = metric == "uncovered" and -delta or delta
	return improvement > 0 and "green" or "red"
end

local function format_metric(value, metric, delta)
	if value == nil then return "N/A" end
	if math.abs(value) < 0.000001 then value = 0 end
	if metric == "percent" then
		return string.format(delta and "%+.2f pp" or "%.2f%%", value)
	end
	return string.format(delta and "%+d" or "%d", value)
end

local function comparison_filter(node, mode, metric)
	if mode == "all" then return true end
	if mode == "added" or mode == "removed" or mode == "unchanged" then return node.status == mode end
	if mode == "changed" then return node.status ~= "unchanged" and node.status ~= "unavailable" end
	if mode == "unavailable" then return node.status == mode or node.children_unavailable end
	if node.ambiguous or metric == "statements" then return false end
	local delta = metric_change(node, metric)
	if delta == nil then return false end
	return (mode == "improved" and delta > 0.000001) or (mode == "regressed" and delta < -0.000001)
end

local function comparison_compare(a, b, mode, metric)
	local function score(node)
		local delta = metric_change(node, metric)
		local value = metric_value(node.stats.new, metric)
		if mode == "improved" then return delta or -math.huge end
		if mode == "regressed" then return delta and -delta or -math.huge end
		if mode == "absolute" then return delta and math.abs(delta) or -math.huge end
		if mode == "highest" then return value or -math.huge end
		if mode == "lowest" then return value and -value or -math.huge end
	end
	local x, y = score(a), score(b)
	if x ~= nil and x ~= y then return x > y end
	if a.name ~= b.name then return a.name < b.name end
	return a.key < b.key
end

local function comparison_source(node, context, session)
	if not node or not node.new or node.ambiguous then
		notify("Candidate source unavailable or ambiguous")
		return
	end
	local item = node.new
	if item.kind ~= "file" and item.kind ~= "function" and item.kind ~= "method" then return end
	local entry = session.comparison and session.comparison.candidate
	local profile_path = item.profile_path
	if not profile_path and context.current and context.current.new then
		profile_path = context.current.new.profile_path
	end
	-- Function positions must be checked against the candidate snapshot, never the active report.
	if item.kind ~= "file" and (not profile_path or not entry or not history.is_fresh(entry, profile_path)) then
		notify("Coverage positions are outdated")
		return
	end
	if item.stale or item.error then
		notify("Source unavailable or outdated"); return
	end
	open_source(item, {
		application = context.application,
		source_win = context.source_win,
		data = entry,
		current = { profile_path = profile_path },
	})
end

local function comparison_selector(context, session)
	local result = session.comparison

	local function select_snapshots()
		coverage.select_comparison(function(value)
			if not context.application:valid() then
				return
			end

			session.comparison = value
			session.saved.comparison = value

			context.application:load(
				context.application.tabs.comparison,
				false
			)
		end, context.root)
	end

	return {
		{
			type = "heading",
			text = "COVERAGE COMPARISON",
		},
		{
			type = "text",

			text = "  Baseline: "
				.. (
					result
					and snapshot_name(result.baseline)
					or "Not selected"
				),

			color = result and "cyan" or "muted",
		},
		{
			type = "text",

			text = "  Candidate: "
				.. (
					result
					and snapshot_name(result.candidate)
					or "Not selected"
				),

			color = result and "cyan" or "muted",
		},
		{
			type = "space",
		},
		{
			type = "text",
			id = "select-snapshots",

			text = result
				and "  [ Change snapshots ]"
				or "  [ Select snapshots ]",

			color = "blue",
			selectable = true,
			on_select = select_snapshots,
		},
		{
			type = "space",
		},
		{
			type = "separator",
		},
	}
end

local function comparison_components(context, session)
	local result = session.comparison
	local node = context.current

	local components =
		comparison_selector(context, session)

	if not result or not node then
		components[#components + 1] = {
			type = "text",

			text = "  Select two snapshots to compare coverage.",

			color = "muted",
		}

		return components
	end

	local metric = session.metric

	components[#components + 1] = {
		type = "text",

		text = "  "
			.. context.breadcrumb
			.. "    Metric: "
			.. metric,

		color = "muted",
	}

	components[#components + 1] = {
		type = "cards",
		columns = 3,
		large = true,

		items = {
			{
				label = "Baseline",

				value = format_metric(
					metric_value(node.stats.old, metric),
					metric
				),

				color = "cyan",
			},
			{
				label = "Candidate",

				value = format_metric(
					metric_value(node.stats.new, metric),
					metric
				),

				color = "cyan",
			},
			{
				label = "Delta",

				value = format_metric(
					metric_delta(node, metric),
					metric,
					true
				),

				color = delta_color(
					metric_delta(node, metric),
					metric
				),
			},
		},
	}
	if node.children_unavailable or node.ambiguous then
		components[#components + 1] = {
			type = "text",
			text =
			"  Function comparison unavailable: stale source or ambiguous identity.",
			color = "yellow"
		}
	end
	components[#components + 1] = {
		type = "table",
		id = "comparison",
		source = "children",
		hierarchical = true,
		sortable = true,
		filterable = true,
		reset_selection = true,
		sort_modes = comparison_sorts,
		filter_modes = comparison_filters,
		sort = config.comparison.default_sort,
		default_filter = config.comparison.default_filter,
		compare = function(a, b, mode) return comparison_compare(a, b, mode, metric) end,
		filter = function(item, mode) return comparison_filter(item, mode, metric) end,
		columns = {
			{
				key = "name",
				label = "NAME",
				flex = 1,
				value = function(item) return item.name .. (item.ambiguous and " [ambiguous]" or "") end
			},
			{ key = "status", label = "STATUS", width = 13 },
			{
				key = "old",
				label = "BASELINE",
				width = 14,
				align = "right",
				value = function(item) return format_metric(metric_value(item.stats.old, metric), metric) end
			},
			{
				key = "new",
				label = "CANDIDATE",
				width = 14,
				align = "right",
				value = function(item) return format_metric(metric_value(item.stats.new, metric), metric) end
			},
			{
				key = "delta",
				label = "DELTA",
				width = 14,
				align = "right",
				value = function(item) return format_metric(metric_delta(item, metric), metric, true) end,
				color = function(_, item) return delta_color(metric_delta(item, metric), metric) end
			},
		},
		on_select = function(item) comparison_source(item, context, session) end,
	}
	return components
end

local function comparison_tab(root, session)
	local function replace(context, result)
		if not context.application:valid() then
			return
		end

		session.comparison = result
		session.saved.comparison = result

		context.application:load(
			context.application.tabs.comparison,
			false
		)
	end

	return {
		id = "comparison",
		label = "Comparison",
		data = {
			load = function() return session.comparison and session.comparison.tree end,
			children = "children",
			identity = "key",
			can_enter = function(node) return #node.children > 0 and not node.ambiguous end,
		},
		footer =
		"Tab Switch | Enter Open | BS Back | c Select | x Swap | m Metric | s Sort | f Filter | o Source | r Refresh | q Close",
		components = function(context) return comparison_components(context, session) end,
		actions = {
			c = {
				handler = function(context)
					-- select_comparison has no cancellation callback; keep this action synchronous.
					coverage.select_comparison(function(result) replace(context, result) end, root)
				end
			},
			x = {
				handler = function(context)
					if not session.comparison then return false end
					local result, err = comparison.swap(session.comparison)
					if not result then return false, err end
					replace(context, result)
					return true
				end
			},
			m = {
				handler = function(context)
					vim.ui.select(metrics, { prompt = "Comparison metric" }, function(metric)
						if metric and context.application:valid() then
							session.metric = metric
							session.saved.metric = metric

							-- Statement counts have no improvement/regression direction.
							local state = context.application.screen.components_state["comparison:comparison"]
							if metric == "statements"
								and state
								and (state.filter == "improved" or state.filter == "regressed") then
								state.filter =
								"all"
							end
							context.application:render()
						end
					end)
				end
			},
			o = { handler = function(context) comparison_source(context.selected or context.current, context, session) end },
			r = {
				handler = function(context)
					if not session.comparison then return false end
					local result, err = comparison.build(session.comparison.baseline, session.comparison.candidate)
					if not result then return false, err end
					replace(context, result)
					return true
				end
			},
		},
	}
end

local descriptions = {
	runner = {
		description =
		"Go test execution and coverage collection.",

		covermode =
		"Coverage instrumentation mode: set, count or atomic.",

		timeout =
		"Maximum test execution duration, for example 10m or 30s.",

		race =
		"Enable race detection. Requires atomic coverage mode.",

		autosave =
		"Save modified buffers before running coverage.",

		coverpkg =
		"Include project packages in coverage instrumentation.",

		build_tags =
		"Additional Go build tags used during test execution.",

		extra_args =
		"Additional arguments passed to the Go test command.",
	},

	highlight = {
		description =
		"Source code coverage visualization.",

		enabled =
		"Enable coverage highlighting in the editor.",

		mode =
		"Display coverage using signs, backgrounds or both.",

		show_covered =
		"Highlight statements covered by tests.",

		show_uncovered =
		"Highlight statements not covered by tests.",

		show_partial =
		"Display partially covered source lines.",

		priority =
		"Priority of coverage highlight decorations.",
	},

	statistics = {
		description =
		"Coverage statistics, thresholds and presentation.",

		high_threshold =
		"Minimum percentage considered high coverage.",

		medium_threshold =
		"Minimum percentage considered medium coverage.",

		precision =
		"Number of decimal places in coverage percentages.",

		default_sort =
		"Initial sorting criterion for coverage statistics.",

		default_filter =
		"Initial filter applied to coverage statistics.",

		show_progress_bar =
		"Display visual coverage progress bars.",
	},

	history = {
		description =
		"Automatic coverage snapshot management.",

		auto_save =
		"Automatically save coverage results to history.",

		auto_restore =
		"Automatically restore previously collected coverage.",
	},

	comparison = {
		description =
		"Default coverage snapshot comparison settings.",

		default_sort =
		"Initial sorting criterion for comparison results.",

		default_filter =
		"Initial filter applied to comparison results.",

		default_metric =
		"Default metric used when comparing coverage snapshots.",
	},
}

local function open_application(report, options)
	options = options or {}

	local root = options.root
		or (report and report.root)
		or coverage.get_root()

	if not root then
		notify("Go module not found")
		return
	end

	local saved = comparison_sessions[root] or {}

	comparison_sessions[root] = saved

	local session = {
		report = report,

		comparison = options.comparison
			or saved.comparison,

		metric = saved.metric
			or config.comparison.default_metric,

		saved = saved,
	}

	local report_definition = report_tab(root, report)

	report_definition.data = provider.report(root)

	report_definition.data.load = function()
		return session.report
			or coverage.get_statistics(root)
	end

	return ui.application({
		title = "Go Coverage",
		filetype = "go-coverage",

		width = 0.95,
		height = 0.90,

		active = options.active or "report",

		context = {
			root = root,
			source_win = vim.api.nvim_get_current_win(),
		},

		tabs = {
			report_definition,
			comparison_tab(root, session),
			history_tab(root, session),
		},
	})
end

function M.open(report)
	return open_application(report)
end

function M.open_history(root)
	return open_application(nil, {
		root = root,
		active = "history",
	})
end

function M.open_comparison(result)
	if not result then
		notify("No coverage comparison")
		return
	end

	return open_application(nil, {
		root = result.root,
		active = "comparison",
		comparison = result,
	})
end

function M.open_settings()
	local adapter = require(
		"core.ui_v2.settings.adapter"
	)

	return ui.settings(adapter.nested({
		title = "Coverage Settings",

		config = config,
		categories = config.schema,
		descriptions = descriptions,

		integer_numbers = true,
	}))
end

return M
