local M = {}

local comparison = require(
	"go_tools.duplicates.ui.comparison"
)

local tree = require("go_tools.duplicates.ui.tree")

local function percent(value)
    if value == nil then
        return ""
    end

    return string.format("%.2f%%", value)
end

local function similarity(value)
    if value == nil then
        return ""
    end

    return percent(value * 100)
end

local function density_color(value)
    if type(value) ~= "number" then
        return "muted"
    end

    if value >= 20 then
        return "red"
    elseif value >= 10 then
        return "yellow"
    end

    return "green"
end

local function kind_color(value)
	return ({
		exact = "red",
		structural = "yellow",
		similar = "blue",
	})[value] or "text"
end

local function column(key, label, width, options)
	return vim.tbl_extend("force", {
		key = key,
		label = label,
		width = width,
		align = width and "right" or "left",
	}, options or {})
end

local group_columns = {
	column("name", "GROUP", 50, {
		align = "left",
		color = function(_, row)
			return kind_color(row.duplicate_kind)
		end,
	}),

	column("token_count", "TOKENS", 12),

	column("occurrence_count", "OCCURRENCES", 16),

	column("similarity", "SIMILARITY", 14, {
		format = similarity,
		color = "cyan",
	}),
}

local file_columns = {
	column("name", "FILE"),

	column("total_lines", "LINES", 10),

	column("duplicated_lines", "DUPLICATED", 12),

	column("group_count", "GROUPS", 10),

	column("occurrence_count", "OCCURRENCES", 14),

	column("density", "DENSITY", 12, {
		format = percent,
		color = density_color,
	}),

	column("token_density", "TOKEN DENSITY", 15, {
		format = percent,
		color = density_color,
	}),
}

local package_columns = {
	column("name", "PACKAGE"),

	column("files", "FILES", 8),

	column("affected_files", "AFFECTED", 10),

	column("total_lines", "LINES", 10),

	column("duplicated_lines", "DUPLICATED", 12),

	column("density", "DENSITY", 12, {
		format = percent,
		color = density_color,
	}),

	column("token_density", "TOKEN DENSITY", 15, {
		format = percent,
		color = density_color,
	}),
}

local occurrence_columns = {
	column("name", "FILE"),

	column("row", "LINE", 10, {
		format = function(value)
			return tostring(value + 1)
		end,
	}),

	column("line_count", "LINES", 10),

	column("token_count", "TOKENS", 10),

	column("duplicate_kind", "TYPE", 14, {
		color = kind_color,
	}),

	column("similarity", "SIMILARITY", 14, {
		format = similarity,
		color = "cyan",
	}),
}

local function get_columns(node)
	if node.kind == "groups" then
		return group_columns
	elseif node.kind == "packages" then
		return package_columns
	elseif node.kind == "files" or node.kind == "package" then
		return file_columns
	end

	return occurrence_columns
end

local function metric(label, value, color)
	return {
		label = label,
		value = value,
		color = color or "cyan",
	}
end

local function cards(node)
	if node.kind == "group" then
		return {
			metric("Occurrences", node.occurrence_count, "purple"),
			metric("Tokens", node.token_count),
			metric("Similarity", similarity(node.similarity)),
		}
	end

	if node.kind == "file" or node.kind == "package" then
		return {
			metric("Density", percent(node.density),
				density_color(node.density)),

			metric("Total lines", node.total_lines),

			metric("Duplicated lines", node.duplicated_lines, "yellow"),

			metric("Token density", percent(node.token_density),
				density_color(node.token_density)),
		}
	end

	return nil
end

local function open_source(node, context)
	if not node then
		return
	end

	if not node.path then
		vim.notify(
			"Select a file or occurrence",
			vim.log.levels.WARN
		)
		return
	end

	if vim.fn.filereadable(node.path) ~= 1 then
		vim.notify(
			"Source file not found: " .. node.path,
			vim.log.levels.WARN
		)
		return
	end

	context.application:close()

	if context.source_win
		and vim.api.nvim_win_is_valid(context.source_win) then
		vim.api.nvim_set_current_win(context.source_win)
	end

	vim.cmd.edit(vim.fn.fnameescape(node.path))

	if node.row ~= nil then
		local row = math.min(
			node.row + 1,
			vim.api.nvim_buf_line_count(0)
		)

		local line = vim.api.nvim_buf_get_lines(
			0, row - 1, row, false
		)[1] or ""

		vim.api.nvim_win_set_cursor(0, {
			row,
			math.min(node.col or 0, #line),
		})
	end

	vim.cmd("normal! zvzz")
end

function M.components(context, tab)
	local node = context.current

	if not node then
		return {
			{
				type = "text",
				text = "  No analysis results",
				color = "muted",
			},
		}
	end

	local components = {
		{
			type = "heading",
			text = node.name,
		},
		{
			type = "text",
			text = "  " .. (context.breadcrumb or ""),
			color = "muted",
		},
		{
			type = "space",
		},
	}

	local items = cards(node)

	if items then
		components[#components + 1] = {
			type = "cards",
			columns = #items,
			large = true,
			items = items,
		}

		components[#components + 1] = {
			type = "space",
		}
	end

	if node.kind == "groups" then
		components[#components + 1] = {
			type = "segments",
			items = {
				{ text = "  ● Exact", color = "red" },
				{ text = "    ● Structural", color = "yellow" },
				{ text = "    ● Similar", color = "blue" },
			},
		}

		components[#components + 1] = {
			type = "space",
		}
	end

	components[#components + 1] = {
		type = "table",
		id = "duplicates:" .. tab .. ":" .. node.id,

		source = "children",

		tree = {
			children = "children",
			indent = 4,
		},
		sortable = true,
		filterable = true,

		columns = get_columns(node),

		sort = node.kind == "groups" and "token_count"
			or (node.kind == "packages" or node.kind == "files")
			and "density"
			or nil,

		descending = true,

		row_id = "id",

		on_select = function(item)
			if item and item.kind == "occurrence" then
				open_source(item, context)
			end
		end,
	}

	return components
end

function M.tab(result, id, label)
	return {
		id = id,
		label = label,

		data = tree.provider(result, id),

		footer = "Tab Switch | Enter Expand/Open | c Compare | o Source | s Sort | f Filter | q Close",
		components = function(context)
			return M.components(context, id)
		end,

		actions = {
			o = {
				target = "selected",

				handler = function(node, context)
					open_source(node, context)
				end,
			},
			c = {
				target = "selected",

				handler = function(node, context)
					if not node or not node.group then
						vim.notify(
							"Select a duplicate group or occurrence",
							vim.log.levels.WARN
						)
						return
					end

					comparison.compare(
						context.root,
						node.group,
						node.occurrence
					)
				end,
			},
		},
	}
end

return M
