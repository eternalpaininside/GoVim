local ui = require("core.ui.functional")

local M = {}

local function resolve(value, screen)
	if type(value) == "function" then
		return value(screen.state, screen)
	end

	return value
end

local function get_state(screen, component)
	screen.component_states = screen.component_states or {}

	local id = assert(component.id, "Table requires an id")

	if not screen.component_states[id] then
		local sort = component.default_sort or {}

		screen.component_states[id] = {
			sort = sort.key,
			descending = sort.descending == true,

			filter = component.default_filter or "",

			expanded = {},
		}
	end

	return screen.component_states[id]
end

local function get_value(row, column)
	if column.value then
		return column.value(row)
	end

	return row[column.key]
end

local function get_id(component, row)
	local id

	if type(component.row_id) == "function" then
		id = component.row_id(row)
	else
		id = row[component.row_id or "id"]
	end

	assert(id ~= nil, "Table row requires an id")

	if component.qualified_ids == false then return tostring(id) end
	return component.id .. ":" .. tostring(id)
end

local function format_value(value, row, column)
	if type(column.format) == "function" then
		return tostring(column.format(value, row))
	end

	if value == nil then
		return "N/A"
	end

	if column.format == "number" then
		return ui.number(value)
	end

	if column.format == "percent" then
		return string.format("%.2f%%", value)
	end

	if type(value) == "boolean" then
		return value and "Yes" or "No"
	end

	return tostring(value)
end

local function get_color(value, row, column)
	if type(column.color) == "function" then
		return column.color(value, row)
	end

	return column.color or "text"
end

local function find_column(columns, key)
	for _, column in ipairs(columns) do
		if column.key == key then
			return column
		end
	end
end

local function matches(row, columns, filter)
	if filter == "" then
		return true
	end

	for _, column in ipairs(columns) do
		if column.filterable ~= false then
			local value = format_value(
				get_value(row, column),
				row,
				column
			)

			if value:lower():find(filter, 1, true) then
				return true
			end
		end
	end

	return false
end

local function compare(a, b)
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
		and type(b) == "number" then
		return a < b and -1 or 1
	end

	a = tostring(a):lower()
	b = tostring(b):lower()

	if a == b then
		return 0
	end

	return a < b and -1 or 1
end

local function get_rows(component, screen, state)
	local source = resolve(component.rows, screen) or {}
	local rows = {}

	for _, row in ipairs(source) do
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
				component.columns,
				tostring(state.filter):lower()
			)
		end

		if accepted then
			rows[#rows + 1] = row
		end
	end

	local column = find_column(
		component.columns,
		state.sort
	)

	if component.compare then
		table.sort(rows, function(a, b)
			return component.compare(
				a,
				b,
				state.sort,
				state.descending
			)
		end)
	elseif column then
		table.sort(rows, function(a, b)
			local av = get_value(a, column)
			local bv = get_value(b, column)

			if av == nil and bv ~= nil then
				return false
			end

			if bv == nil and av ~= nil then
				return true
			end

			local order = compare(av, bv)

			if order == 0 then
				return get_id(component, a)
					< get_id(component, b)
			end

			if state.descending then
				return order > 0
			end

			return order < 0
		end)
	end

	return rows, #source
end

local function calculate_widths(columns, width)
	local count = #columns
	local available = width - (count - 1) * 2

	if available < count then
		return nil
	end

	local widths = {}
	local flexible = {}
	local used = 0
	local total_flex = 0

	for index, column in ipairs(columns) do
		local size

		if column.width then
			size = math.max(1, math.floor(column.width))
		else
			size = math.max(1, column.min_width or 6)

			local weight = math.max(1, column.flex or 1)

			flexible[#flexible + 1] = {
				index = index,
				weight = weight,
			}

			total_flex = total_flex + weight
		end

		widths[index] = size
		used = used + size
	end

	-- Shrink columns if the window is too narrow.
	while used > available do
		local largest

		for index, size in ipairs(widths) do
			if size > 1 and (
					not largest or size > widths[largest]
				) then
				largest = index
			end
		end

		if not largest then
			break
		end

		widths[largest] = widths[largest] - 1
		used = used - 1
	end

	local remaining = available - used

	-- Distribute free space between flexible columns.
	for index, item in ipairs(flexible) do
		local extra

		if index == #flexible then
			extra = remaining
		else
			extra = math.floor(
				remaining * item.weight / total_flex
			)
		end

		widths[item.index] = widths[item.index] + extra

		remaining = remaining - extra
		total_flex = total_flex - item.weight
	end

	return widths
end

local function render_header(
	document, component, state, widths
)
	local columns = {}

	for index, column in ipairs(component.columns) do
		local label = column.label or column.key

		if index == 1 and component.expandable then
			label = "  " .. label
		end

		if state.sort == column.key then
			label = label
				.. (state.descending and " ↓" or " ↑")
		end

		columns[index] = {
			name = label,
			width = widths[index],
			right = column.align == "right",
		}
	end

	columns[1].name = "  " .. columns[1].name
	columns[1].width = columns[1].width + 2

	ui.table_header(document, columns)
end

local function render_row(
	document, component, screen, state, row, widths
)
	local id = get_id(component, row)
	local segments = { { "  " } }
    local expanded = state.expanded[id]
    if component.is_expanded then expanded = component.is_expanded(row, screen) end

	for index, column in ipairs(component.columns) do
		local value = get_value(row, column)
		local text = format_value(value, row, column)

		if index == 1 and component.expandable then
			text = (expanded and "▾ " or "▸ ")
				.. text
		end

		if index > 1 then
			segments[#segments + 1] = { "  " }
		end

		segments[#segments + 1] = {
			ui.fit(
				text,
				widths[index],
				column.align == "right"
			),
			get_color(value, row, column),
		}
	end

	local action = function()
		if component.expandable then
			state.expanded[id] = not state.expanded[id]

			screen:render()
		elseif component.on_select then
			if type(component.on_select) == "table" then
                screen:command(vim.tbl_extend("force", { raw = true }, component.on_select))
            else component.on_select(row, screen) end
		end
	end

    if component.row_actions then action = component.row_actions(row, screen) end
	ui.segments(document, segments, action, id)
    document.rows, document.row_tables = document.rows or {}, document.row_tables or {}
    local line = #document.lines
    document.rows[line], document.row_tables[line] = row, component

	if expanded and component.details then
        require("core.ui.renderer").render(document, component.details(row, screen.state, screen), screen)
    elseif expanded and component.render_details then
		component.render_details(
			document,
			row,
			screen
		)
	end
end

function M.selected_row(screen, component)
    component = M.resolve(component, screen)
	local id = screen:selected_id()

	if not id then
		return nil
	end

	local state = get_state(screen, component)
	local rows = get_rows(component, screen, state)

	for _, row in ipairs(rows) do
		if get_id(component, row) == id then
			return row
		end
	end
end


local function get_selectable_rows(screen, component)
	local rows = {}
	local prefix = component.id .. ":"

	for row, id in pairs(screen.document.ids) do
		if type(id) == "string"
			and id:sub(1, #prefix) == prefix then
			rows[#rows + 1] = row
		end
	end

	table.sort(rows)

	return rows
end

function M.select_first(component, screen)
	local rows = get_selectable_rows(
		screen,
		component
	)

	if rows[1] then
		vim.api.nvim_win_set_cursor(
			screen.window.win,
			{ rows[1], 0 }
		)
	end
end

function M.move(component, screen, direction)
	local rows = get_selectable_rows(
		screen,
		component
	)

	if #rows == 0 then
		return
	end

	local current = vim.api.nvim_win_get_cursor(
		screen.window.win
	)[1]

	local target

	if direction > 0 then
		target = rows[#rows]

		for _, row in ipairs(rows) do
			if row > current then
				target = row
				break
			end
		end
	else
		target = rows[1]

		for index = #rows, 1, -1 do
			if rows[index] < current then
				target = rows[index]
				break
			end
		end
	end

	vim.api.nvim_win_set_cursor(
		screen.window.win,
		{ target, 0 }
	)
end

local function mode_label(modes, value, descending)
	for _, mode in ipairs(modes or {}) do
		if mode.value == value
			and (
				mode.descending == nil
				or mode.descending == descending
			) then
			return mode.label
		end
	end

	return tostring(value or "")
end

function M.bind(component, screen)
	local state = get_state(screen, component)
	local keys = component.keys or {}
	local function refresh()
		screen:render()

		if component.reset_selection then
			M.select_first(component, screen)
		end
	end

	if component.sortable then
		screen:map(keys.sort or "s", function()
			local modes = component.sort_modes

			if not modes then
				modes = {}

				for _, column in ipairs(component.columns) do
					if column.sortable ~= false then
						modes[#modes + 1] = {
							label = column.label or column.key,
							value = column.key,
						}
					end
				end
			end

			vim.ui.select(modes, {
				prompt = "Sort by:",

				format_item = function(mode)
					return mode.label
						.. (
							mode.value == state.sort
                            and (mode.descending == nil or mode.descending == state.descending)
							and " (active)"
							or ""
						)
				end,
			}, function(mode)
				if not mode or not screen:valid() then
					return
				end

				state.sort = mode.value

				if mode.descending ~= nil then
					state.descending = mode.descending
				end

				refresh()
			end)
		end)

		if component.sort_direction ~= false then
			screen:map(keys.direction or "d", function()
				state.descending = not state.descending
				refresh()
			end)
		end
	end

	if component.filterable then
		screen:map(keys.filter or "f", function()
			if component.filter_modes then
				vim.ui.select(component.filter_modes, {
					prompt = "Filter:",

					format_item = function(mode)
						return mode.label
							.. (
								mode.value == state.filter
								and " (active)"
								or ""
							)
					end,
				}, function(mode)
					if not mode or not screen:valid() then
						return
					end

					state.filter = mode.value
					refresh()
				end)
			else
				vim.ui.input({
					prompt = "Filter: ",
					default = state.filter,
				}, function(value)
					if value == nil or not screen:valid() then
						return
					end

					state.filter = value
					refresh()
				end)
			end
		end)
	end

	if component.on_select or component.on_open then
		screen:map(keys.open or "o", function()
			local row = M.selected_row(screen, component)

			if component.on_open then
				component.on_open(row, screen)
			elseif row then
				if type(component.on_select) == "table" then
                screen:command(vim.tbl_extend("force", { raw = true }, component.on_select))
            else component.on_select(row, screen) end
			end
		end)
	end

	if component.restrict_navigation then
		ui.bind_movement(
			function(key, callback)
				screen:map(key, callback)
			end,

			function(direction)
				M.move(component, screen, direction)
			end
		)
	end
end

function M.resolve(component, screen)
	local resolved = vim.tbl_extend("force", {}, component)

	resolved.columns = {}

	for _, column in ipairs(
		resolve(component.columns, screen) or {}
	) do
		if resolve(column.visible, screen) ~= false then
			local copy = vim.tbl_extend("force", {}, column)

			copy.label = resolve(column.label, screen)

			resolved.columns[#resolved.columns + 1] = copy
		end
	end

	return resolved
end

function M.render(document, component, screen)
	component = M.resolve(component, screen)

	assert(type(component.columns) == "table")
	assert(#component.columns > 0)
	local state = get_state(screen, component)
	local rows, total = get_rows(
		component,
		screen,
		state
	)

	if component.title then
		ui.heading(
			document,
			resolve(component.title, screen)
		)
	end

	if component.controls ~= false then
	ui.segments(document, {
		{ "  Rows: ",      "muted" },
		{ tostring(#rows), "cyan" },
		{ " / " .. total,  "muted" },
	})

	if component.filterable then
		ui.segments(document, {
			{ "  Filter: ", "blue" },
			{
				state.filter ~= ""
				and mode_label(
					component.filter_modes,
					state.filter
				)
				or "[Press f to filter]",
				state.filter ~= ""
				and "cyan"
				or "muted",
			},
		})
	end

	if component.sort_modes then
		ui.segments(document, {
			{ "  Sort: ", "blue" },
			{
				mode_label(
					component.sort_modes,
					state.sort,
					state.descending
				),
				"cyan",
			},
		})
	end

	end
	if component.spacing ~= false then ui.add(document, "") end
	local widths = calculate_widths(
		component.columns,
		document.width - 2
	)

	if not widths then
		ui.add(document, "Window too narrow", "red")
		return
	end

	render_header(document, component, state, widths)

	for _, row in ipairs(rows) do
		render_row(
			document,
			component,
			screen,
			state,
			row,
			widths
		)
	end

	if #rows == 0 then
		ui.add(document, "  No matching rows", "muted")
	end

	if component.separator ~= false then ui.separator(document) end
end

return M
