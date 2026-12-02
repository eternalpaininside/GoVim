local document = require("core.ui_v2.document")

local M = {}

local function resolve(value, screen)
	if type(value) == "function" then
		return value(screen.state, screen)
	end

	return value
end

local function get_value(row, column)
	if column.value then
		return column.value(row)
	end

	return row[column.key]
end

local function format_value(row, column)
	local value = get_value(row, column)

	if column.format then
		value = column.format(value, row)
	end

	return tostring(value == nil and "" or value)
end

local function get_color(row, column)
	if type(column.color) == "function" then
		return column.color(
			get_value(row, column),
			row
		)
	end

	return column.color
end

local function get_row_id(component, row, index)
	local id

	if type(component.row_id) == "function" then
		id = component.row_id(row)
	elseif type(component.row_id) == "string" then
		id = row[component.row_id]
	else
		id = row.id
	end

	if id == nil then
		id = index
	end

	return component.id
		.. ":"
		.. type(id)
		.. ":"
		.. tostring(id)
end

local function calculate_widths(columns, width)
	local widths = {}
	local gap = 2

	if width < #columns * 3 - 2 then
		gap = 0
	end

	local available = math.max(
		#columns,
		width - gap * (#columns - 1)
	)

	local fixed = 0
	local flex = 0

	for index, column in ipairs(columns) do
		if column.width then
			widths[index] = math.max(
				1,
				math.floor(column.width)
			)

			fixed = fixed + widths[index]
		else
			widths[index] = 1
			flex = flex + (column.flex or 1)
		end
	end

	local remaining = math.max(
		0,
		available - fixed
	)

	if flex > 0 then
		for index, column in ipairs(columns) do
			if not column.width then
				widths[index] = math.max(
					1,
					math.floor(
						remaining
						* (column.flex or 1)
						/ flex
					)
				)
			end
		end
	end

	local total = 0

	for _, value in ipairs(widths) do
		total = total + value
	end

	while total > available do
		local largest

		for index, value in ipairs(widths) do
			if value > 1
				and (
					not largest
					or value > widths[largest]
				)
			then
				largest = index
			end
		end

		if not largest then
			break
		end

		widths[largest] = widths[largest] - 1
		total = total - 1
	end

	while total < available do
		local target

		for index = #columns, 1, -1 do
			if not columns[index].width then
				target = index
				break
			end
		end

		target = target or #columns

		widths[target] = widths[target] + 1
		total = total + 1
	end

	return widths, gap
end

local function matches(row, columns, query)
	if query == "" then
		return true
	end

	query = vim.fn.tolower(query)

	for _, column in ipairs(columns) do
		if column.filterable ~= false then
			local value = vim.fn.tolower(
				format_value(row, column)
			)

			if value:find(query, 1, true) then
				return true
			end
		end
	end

	return false
end

local function find_column(columns, key)
	for _, column in ipairs(columns) do
		if column.key == key then
			return column
		end
	end
end

local function compare_values(a, b)
	if a == b then
		return 0
	end

	if a == nil then
		return 1
	end

	if b == nil then
		return -1
	end

	if type(a) == "number"
		and type(b) == "number"
	then
		return a < b and -1 or 1
	end

	a = vim.fn.tolower(tostring(a))
	b = vim.fn.tolower(tostring(b))

	if a == b then
		return 0
	end

	return a < b and -1 or 1
end

local function mode_label(modes, value)
	for _, mode in ipairs(modes or {}) do
		if mode.value == value then
			return mode.label or mode.name or value
		end
	end

	return tostring(value or "")
end

local function choose_mode(modes, current, prompt, callback)
	vim.ui.select(modes, {
		prompt = prompt,

		format_item = function(mode)
			local label = mode.label or mode.name

			if mode.value == current then
				label = label .. " (active)"
			end

			return label
		end,
	}, function(mode)
		if mode then
			callback(mode.value)
		end
	end)
end

local function prepare_rows(
	component,
	columns,
	rows,
	state,
	screen
)
	local result = {}

	for index, row in ipairs(rows) do
		local accepted

		if component.filter then
			accepted = component.filter(
				row,
				state.filter,
				screen
			)
		else
			accepted = matches(
				row,
				columns,
				state.filter
			)
		end

		if accepted then
			result[#result + 1] = {
				data = row,
				index = index,
				id = get_row_id(component, row, index),
			}
		end
	end

	if component.compare then
		table.sort(result, function(a, b)
			return component.compare(
				a.data,
				b.data,
				state.sort,
				screen
			)
		end)

		return result
	end

	local column = find_column(columns, state.sort)

	if column then
		table.sort(result, function(a, b)
			local av = get_value(a.data, column)
			local bv = get_value(b.data, column)

			local comparison

			if column.compare then
				comparison = column.compare(
					av,
					bv,
					a.data,
					b.data
				)
			else
				comparison = compare_values(av, bv)
			end

			if comparison == 0 then
				return a.index < b.index
			end

			if state.descending then
				return comparison > 0
			end

			return comparison < 0
		end)
	end

	return result
end

local function choose_sort(
	component,
	columns,
	state,
	screen
)
	local choices = {}

	for _, column in ipairs(columns) do
		if column.sortable ~= false then
			choices[#choices + 1] = column
		end
	end

	vim.ui.select(choices, {
		prompt = "Sort by",

		format_item = function(column)
			local label = column.label or column.key

			if state.sort == column.key then
				label = label
					.. (state.descending and " ↓" or " ↑")
			end

			return label
		end,
	}, function(column)
		if not column or not screen:valid() then
			return
		end

		if state.sort == column.key then
			state.descending = not state.descending
		else
			state.sort = column.key
			state.descending = false
		end

		screen:render()
	end)
end

local function edit_filter(state, screen)
	vim.ui.input({
		prompt = "Filter: ",
		default = state.filter,
	}, function(value)
		if value == nil or not screen:valid() then
			return
		end

		state.filter = value
		screen:render()
	end)
end

local function create_actions(component, columns, state)
	local actions = {}

	local function refresh(screen)
		if not screen:valid() then
			return
		end

		screen:render()

		if component.reset_selection then
			screen:select_first()
		end
	end

	if component.sortable then
		actions.s = function(_, screen)
			if component.sort_modes then
				choose_mode(
					component.sort_modes,
					state.sort,
					"Sort by",
					function(value)
						state.sort = value
						refresh(screen)
					end
				)
			else
				choose_sort(
					component,
					columns,
					state,
					screen
				)
			end
		end

		if not component.sort_modes then
			actions.d = function(_, screen)
				if state.sort then
					state.descending = not state.descending
					refresh(screen)
				end
			end
		end
	end

	if component.filterable then
		actions.f = function(_, screen)
			if component.filter_modes then
				choose_mode(
					component.filter_modes,
					state.filter,
					"Filter by",
					function(value)
						state.filter = value
						refresh(screen)
					end
				)
			else
				edit_filter(state, screen)
			end
		end

		actions.F = function(_, screen)
			state.filter = component.default_filter or ""
			refresh(screen)
		end
	end

	return vim.tbl_extend(
		"force",
		actions,
		component.actions or {}
	)
end

local function render_status(
	doc,
	component,
	columns,
	rows,
	total,
	state
)
	local segments = {
		{ text = "  Rows: ", color = "muted" },
		{
			text = tostring(#rows) .. " / " .. tostring(total),
			color = "cyan",
		},
	}

	local column = find_column(columns, state.sort)

	if component.sortable and state.sort then
		local label

		if component.sort_modes then
			label = mode_label(
				component.sort_modes,
				state.sort
			)
		elseif column then
			label = (column.label or column.key)
				.. (state.descending and " ↓" or " ↑")
		end

		if label then
			segments[#segments + 1] = {
				text = "    Sort: ",
				color = "muted",
			}

			segments[#segments + 1] = {
				text = label,
				color = "blue",
			}
		end
	end

	if component.filterable then
		local label = component.filter_modes
			and mode_label(component.filter_modes, state.filter)
			or state.filter

		if label == "" then
			label = "All"
		end

		segments[#segments + 1] = {
			text = "    Filter: ",
			color = "muted",
		}

		segments[#segments + 1] = {
			text = label,
			color = label == "All" and "muted" or "yellow",
		}
	end

	doc:segments(segments)
end

local function render_header(
	doc,
	columns,
	widths,
	gap,
	state
)
	local segments = {
		{ text = "  " },
	}

	for index, column in ipairs(columns) do
		local label = column.label or column.key
		local active = state.sort == column.key

		if active then
			label = label
				.. (state.descending and " ↓" or " ↑")
		end

		segments[#segments + 1] = {
			text = document.fit(
				label,
				widths[index],
				column.align
			),

			color = active and "cyan" or "heading",
		}

		if index < #columns then
			segments[#segments + 1] = {
				text = string.rep(" ", gap),
			}
		end
	end

	doc:segments(segments)
end

local function tree_children(component, row)
	local accessor = component.tree.children or "children"

	if type(accessor) == "function" then
		return accessor(row) or {}
	end

	return row[accessor] or {}
end

local function flatten_tree(
	component,
	columns,
	rows,
	state,
	screen,
	depth,
	parent_id
)
	local result = {}

	for _, item in ipairs(rows) do
		if parent_id then
			item.id = parent_id .. "/" .. item.id
		end

		local children = tree_children(
			component,
			item.data
		)

		item.depth = depth
		item.has_children = #children > 0
		item.expanded = state.expanded[item.id] == true

		result[#result + 1] = item

		if item.has_children and item.expanded then
			local nested = prepare_rows(
				component,
				columns,
				children,
				state,
				screen
			)

			local descendants = flatten_tree(
				component,
				columns,
				nested,
				state,
				screen,
				depth + 1,
				item.id
			)

			vim.list_extend(result, descendants)
		end
	end

	return result
end

local function render_row(
	doc,
	component,
	columns,
	widths,
	gap,
	item
)
	local segments = {
		{ text = "  " },
	}

	for index, column in ipairs(columns) do
		local value = format_value(item.data, column)

		if component.tree and index == 1 then
			local indent = string.rep(
				" ",
				(item.depth or 0)
				* (component.tree.indent or 4)
			)

			local marker = "  "

			if item.has_children then
				marker = item.expanded and "▼ " or "▶ "
			end

			value = indent .. marker .. value
		end

		segments[#segments + 1] = {
			text = document.fit(
				value,
				widths[index],
				column.align
			),

			color = get_value(item.data, column) ~= nil
				and (get_color(item.data, column) or "text")
				or "muted",
		}

		if index < #columns then
			segments[#segments + 1] = {
				text = string.rep(" ", gap),
			}
		end
	end

	local interactive = component

	if component.tree then
		interactive = vim.tbl_extend(
			"force",
			{},
			component,
			{
				on_select = function(row, screen, selected)
					if item.has_children then
						component.toggle_tree(item.id, screen)
						return
					end

					if component.on_select then
						component.on_select(row, screen, selected)
					end
				end,
			}
		)
	end

	doc:segments(segments, {
		id = item.id,
		data = item.data,
		component = interactive,
		selectable = true,
	})
end

function M.render(doc, component, screen)
	assert(
		type(component.id) == "string",
		"Table component requires a string id"
	)

	local definitions = resolve(
		component.columns,
		screen
	)

	local columns = {}

	for _, definition in ipairs(definitions or {}) do
		if resolve(definition.visible, screen) ~= false then
			local column = vim.tbl_extend(
				"force",
				{},
				definition
			)

			column.label = resolve(
				definition.label,
				screen
			)

			columns[#columns + 1] = column
		end
	end

	assert(#columns > 0, "Table requires columns")

	local source = resolve(
		component.rows,
		screen
	) or {}

	local state = screen:component_state(
		component.id,
		{
			sort = component.sort,
			descending = component.descending == true,
			filter = component.default_filter or "",
		}
	)

	local rows = prepare_rows(
		component,
		columns,
		source,
		state,
		screen
	)

	state.expanded = state.expanded or {}

	if component.tree then
		rows = flatten_tree(
			component,
			columns,
			rows,
			state,
			screen,
			0,
			nil
		)
	end

	local widths, gap = calculate_widths(
		columns,
		math.max(1, doc.width - 4)
	)

	local interactive = vim.tbl_extend(
		"force",
		{},
		component,
		{
			actions = create_actions(
				component,
				columns,
				state
			),
		}
	)

	if component.tree then
		interactive.toggle_tree = function(id, current_screen)
			state.expanded[id] = not state.expanded[id]

			current_screen:render()
			current_screen:select(id)
		end
	end

	if component.title then
		doc:heading(component.title)
	end

	if component.show_status ~= false then
		render_status(
			doc,
			component,
			columns,
			rows,
			#source,
			state
		)

		doc:space()
	end

	render_header(
		doc,
		columns,
		widths,
		gap,
		state
	)

	doc:separator()

	if #rows == 0 then
		local empty = vim.tbl_extend(
			"force",
			{},
			interactive
		)

		empty.on_select = nil

		doc:add(
			"  " .. (
				component.empty_text
				or "No matching rows"
			),
			{
				color = "muted",
				id = component.id .. ":empty",
				component = empty,
				selectable = true,
			}
		)

		return
	end

	for index, item in ipairs(rows) do
		render_row(
			doc,
			interactive,
			columns,
			widths,
			gap,
			item
		)

		if component.row_separators
			and index < #rows then
			doc:separator("row_separator")
		end
	end
end

return M
