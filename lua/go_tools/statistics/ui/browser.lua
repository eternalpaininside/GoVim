local M = {}

local tree = require("go_tools.statistics.ui.tree")
local config = require("go_tools.statistics.config")

local function column(key, label, width, options)
	return vim.tbl_extend("force", {
		key = key,
		label = label,
		width = width,
		align = width and "right" or "left",
	}, options or {})
end

local function name_color(_, row)
	if row.kind == "package" then
		return "blue"
	elseif row.kind == "symbol" then
		return "purple"
	end

	return "text"
end

local function number(value)
	return value == nil and "" or tostring(value)
end

local columns = {
	column("name", "NAME", nil, {
		color = name_color,
	}),

	column("declaration", "TYPE", 12, {
		align = "left",
		color = "purple",
		sortable = false,
	}),

	column("code", "CODE", 9, {
		color = "cyan",
		format = number,
	}),

	column("lines", "TOTAL", 9, {
		color = "text",
		format = number,
	}),

	column("comments", "COMMENTS", 11, {
		color = "green",
		format = number,
	}),

	column("blank", "BLANK", 9, {
		color = "muted",
		format = number,
	}),

	column("complexity", "CC", 8, {
		color = "yellow",
		format = number,
	}),

	column("length", "LENGTH", 9, {
		color = "cyan",
		format = number,
	}),

	column("size", "SIZE", 12, {
		color = "muted",

		format = function(value)
			if value == nil then
				return ""
			end

			return string.format(
				"%.1f KiB",
				value / 1024
			)
		end,
	}),
}

local function matches(row, query)
	if query == "" then
		return true
	end

	query = query:lower()

	for _, key in ipairs({
		"name",
		"path",
		"declaration",
	}) do
		local value = tostring(row[key] or "")

		if value:lower():find(query, 1, true) then
			return true
		end
	end

	for _, child in ipairs(row.children or {}) do
		if matches(child, query) then
			return true
		end
	end

	return false
end

local function open_source(node, context, callbacks)
	if not node or not node.path
		or node.kind == "package" then
		vim.notify(
			"Select a file or declaration",
			vim.log.levels.WARN
		)

		return
	end

	if callbacks.jump then
		callbacks.jump(
			node.path,
			node.row or 1,
			node.col or 0,
			context
		)
	end
end

function M.components(context, tab, callbacks)
	local node = context.current

	if not node then
		return {
			{
				type = "text",
				text = "  No statistics available",
				color = "muted",
			},
		}
	end

	local options = config.get()

	return {
		{
			type = "heading",
			text = tab == "packages"
				and "PROJECT PACKAGES"
				or "PROJECT FILES",
		},

		{
			type = "text",
			text = "  CC = Cyclomatic complexity (sum)",
			color = "muted",
		},

		{ type = "space" },

		{
			type = "table",
			id = "statistics:" .. tab,

			source = "children",

			tree = {
				children = "children",
				indent = 4,
			},

			columns = columns,

			sortable = true,
			filterable = true,

			sort = options.default_sort,
			descending = options.descending,

			row_id = "id",

			filter = function(row, query)
				return matches(row, query)
			end,

			on_select = function(item)
				if item.kind == "symbol"
					or item.kind == "file" then
					open_source(
						item,
						context,
						callbacks
					)
				end
			end,
		},
	}
end

function M.tab(result, id, label, callbacks)
	callbacks = callbacks or {}

	return {
		id = id,
		label = label,
		navigation = "selectable",
 
		data = tree.provider(result, id),

		components = function(context)
			return M.components(
				context,
				id,
				callbacks
			)
		end,

		footer = "Tab Switch | Enter Expand/Open"
			.. " | o Source | s Sort | d Direction"
			.. " | f Filter | F Reset | q Close",

		actions = {
			o = {
				target = "selected",

				handler = function(node, context)
					open_source(
						node,
						context,
						callbacks
					)
				end,
			},
		},
	}
end

return M
