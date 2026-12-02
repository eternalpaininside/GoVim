local M = {}

local views = {
	{ key = "overview",  label = "Overview" },
	{ key = "packages",  label = "Packages" },
	{ key = "files",     label = "Files" },
	{ key = "languages", label = "Languages" },
}

local metrics = {
	{ key = "code",       label = "Code lines" },
	{ key = "lines",      label = "Total lines" },
	{ key = "comments",   label = "Comments" },
	{ key = "blank",      label = "Blank lines" },
	{ key = "functions",  label = "Functions" },
	{ key = "methods",    label = "Methods" },
	{ key = "structs",    label = "Structs" },
	{ key = "interfaces", label = "Interfaces" },
	{ key = "complexity", label = "Complexity" },
	{ key = "size",       label = "Source size (bytes)" },
}

local status_colors = {
	added = "green",
	removed = "red",
	changed = "cyan",
	unchanged = "muted",
}

local function get_label(items, key)
	for _, item in ipairs(items) do
		if item.key == key then
			return item.label
		end
	end

	return key
end

local function number(value)
	if value == nil then
		return "N/A"
	end

	if value % 1 == 0 then
		return string.format("%.0f", value)
	end

	return string.format("%.2f", value)
end

local function delta(value)
	if value == nil then
		return "N/A"
	end

	if value % 1 == 0 then
		return string.format("%+d", value)
	end

	return string.format("%+.2f", value)
end

local function delta_color(value)
	if not value or value == 0 then
		return "muted"
	end

	return value > 0 and "cyan" or "purple"
end

local function metric_row(id, name, metric)
	return {
		id = id,
		name = name,

		before = metric.before,
		after = metric.after,
		delta = metric.delta,

		absolute = math.abs(metric.delta),

		percent = metric.before ~= 0
			and metric.delta / metric.before * 100
			or nil,
	}
end

local function build_children(entry, selected_metric)
	local children = {}

	for _, definition in ipairs(metrics) do
		local metric = entry.metrics[definition.key]

		if metric
			and definition.key ~= selected_metric then
			local row = metric_row(
				definition.key,
				definition.label,
				metric
			)

			row.kind = "metric"
			row.path = entry.name

			children[#children + 1] = row
		end
	end

	return children
end

local function build_rows(session)
	local rows = {}

	local view = session.view or "overview"
	local metric_key = session.metric or "code"

	local entries = session.data[view] or {}

	for _, entry in ipairs(entries) do
		local metric = entry.metrics[metric_key]

		if metric then
			local row = metric_row(
				entry.name,
				entry.name,
				metric
			)

			row.kind = "entry"
			row.path = entry.name
			row.status = entry.status

			row.children = build_children(
				entry,
				metric_key
			)

			rows[#rows + 1] = row
		end
	end

	return rows
end

local function columns()
	return {
		{
			key = "name",
			label = "NAME",
			flex = 1,

			color = function(_, row)
				return row.kind == "metric"
					and "muted"
					or "blue"
			end,
		},
		{
			key = "before",
			label = "BASE",
			width = 12,
			align = "right",
			format = number,
			color = "muted",
		},
		{
			key = "after",
			label = "TARGET",
			width = 12,
			align = "right",
			format = number,
		},
		{
			key = "delta",
			label = "CHANGE",
			width = 12,
			align = "right",
			format = delta,
			color = delta_color,
		},
		{
			key = "percent",
			label = "CHANGE %",
			width = 12,
			align = "right",

			format = function(value)
				return value == nil and "N/A"
					or string.format("%+.2f%%", value)
			end,

			color = delta_color,
		},
		{
			key = "status",
			label = "STATUS",
			width = 12,

			color = function(value)
				return status_colors[value]
					or "muted"
			end,
		},
	}
end

local function matches(row, filter)
	if row.kind == "metric" then
		return true
	end

	if filter == "changed" then
		return row.status ~= "unchanged"
	end

	if filter == "added"
		or filter == "removed"
		or filter == "unchanged" then
		return row.status == filter
	end

	return true
end

local function compare(a, b, mode)
	local key = mode or "absolute"

	if key == "name" then
		return a.name < b.name
	end

	local av = a[key]
	local bv = b[key]

	if av == bv then
		return a.name < b.name
	end

	if av == nil then
		return false
	end

	if bv == nil then
		return true
	end

	return av > bv
end

function M.components(session)
	local view = session.view or "overview"
	local metric = session.metric or "code"

	return {
		{
			type = "heading",
			text = get_label(views, view):upper()
				.. " COMPARISON",
		},
		{
			type = "text",

			text = "  View: "
				.. get_label(views, view)
				.. "    [v] Change",

			color = "cyan",
		},
		{
			type = "text",

			text = "  Metric: "
				.. get_label(metrics, metric)
				.. "    [m] Change",

			color = "cyan",
		},

		{ type = "space" },

		{
			type = "table",

			id = "comparison_details:" .. view,

			rows = build_rows(session),
			row_id = "id",

			tree = {
				children = "children",
				indent = 4,
			},

			columns = columns(),

			sortable = true,
			filterable = true,

			sort = "absolute",
			default_filter = "all",

			compare = compare,
			filter = matches,

			sort_modes = {
				{
					value = "absolute",
					label = "Magnitude of change",
				},
				{
					value = "delta",
					label = "Absolute change",
				},
				{
					value = "percent",
					label = "Relative change",
				},
				{
					value = "before",
					label = "Base value",
				},
				{
					value = "after",
					label = "Target value",
				},
				{
					value = "name",
					label = "Name",
				},
			},

			filter_modes = {
				{
					value = "all",
					label = "All entries",
				},
				{
					value = "changed",
					label = "Changed only",
				},
				{
					value = "added",
					label = "Added",
				},
				{
					value = "removed",
					label = "Removed",
				},
				{
					value = "unchanged",
					label = "Unchanged",
				},
			},
		},

		{ type = "space" },

		{
			type = "text",
			text = "  Change = Target - Base",
			color = "muted",
		},
		{
			type = "text",
			text = "  N/A = percentage unavailable for a zero base",
			color = "muted",
		},
	}
end

local function available_metrics(session)
	local result = {}
	local entries = session.data[session.view] or {}

	for _, definition in ipairs(metrics) do
		for _, entry in ipairs(entries) do
			if entry.metrics[definition.key] then
				result[#result + 1] = definition
				break
			end
		end
	end

	return result
end

local function normalize_metric(session)
	local available = available_metrics(session)

	for _, definition in ipairs(available) do
		if definition.key == session.metric then
			return
		end
	end

	session.metric = available[1]
		and available[1].key
		or "code"
end

local function choose(items, current, prompt, callback)
	vim.ui.select(items, {
		prompt = prompt,

		format_item = function(item)
			return item.label
				.. (item.key == current
					and " (active)"
					or "")
		end,
	}, callback)
end

function M.actions(session)
	return {
		v = {
			async = true,

			handler = function(_, context, done)
				if not session.data then
					done(false)
					return
				end

				choose(
					views,
					session.view or "overview",
					"Comparison view",
					function(item)
						if not item
							or not context.application:valid() then
							done(false)
							return
						end

						session.view = item.key

						if session.view ~= "overview" then
							normalize_metric(session)
						end

						done(true)
					end
				)
			end,
		},

		m = {
			async = true,

			handler = function(_, context, done)
				if not session.data
					or not session.view
					or session.view == "overview" then
					done(false)
					return
				end

				local available = available_metrics(session)

				if #available == 0 then
					done(false, "No available metrics")
					return
				end

				choose(
					available,
					session.metric or "code",
					"Comparison metric",
					function(item)
						if not item
							or not context.application:valid() then
							done(false)
							return
						end

						session.metric = item.key

						done(true)
					end
				)
			end,
		},

		o = {
			target = "selected",

			handler = function(row, context)
				if session.view ~= "files"
					or not row.path then
					return false
				end

				local absolute = row.path:sub(1, 1) == "/"
					and row.path
					or vim.fs.joinpath(
						context.root,
						row.path
					)

				if vim.fn.filereadable(absolute) ~= 1 then
					return false, "Source file is not available"
				end

				context.application:close()

				if vim.api.nvim_win_is_valid(
						context.source_win
					) then
					vim.api.nvim_set_current_win(
						context.source_win
					)
				end

				vim.cmd.edit(
					vim.fn.fnameescape(absolute)
				)

				return true
			end,
		},
	}
end

return M
