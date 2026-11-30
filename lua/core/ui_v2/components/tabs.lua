local M = {}

local function resolve(value, screen)
	if type(value) == "function" then
		return value(screen.state, screen)
	end

	return value
end

local function find_index(tabs, id)
	for index, tab in ipairs(tabs) do
		if tab.id == id then
			return index
		end
	end

	return 1
end

local function switch_tab(
	component,
	tabs,
	state,
	screen,
	index
)
	local target = tabs[index]

	if not target or target.id == state.active then
		return
	end

	state.positions[state.active] =
		screen:save_view()

	state.active = target.id

	screen:render()

	local saved = state.positions[target.id]

	if saved then
		screen:restore_view(saved)
	else
		local row = screen.document:find(
			component.id .. ":tab:" .. target.id
		)

		local selected

		for _, candidate in ipairs(
			screen.document.selectable
		) do
			if row and candidate > row then
				selected = candidate
				break
			end
		end

		screen.window:set_cursor(
			selected or row or 1,
			0
		)
	end

	if component.on_change then
		component.on_change(
			target.id,
			screen
		)
	end
end

local function create_actions(
	component,
	tabs,
	state
)
	local actions = {}

	actions["<Tab>"] = function(_, screen)
		local index = find_index(
			tabs,
			state.active
		)

		switch_tab(
			component,
			tabs,
			state,
			screen,
			index % #tabs + 1
		)
	end

	actions["<S-Tab>"] = function(_, screen)
		local index = find_index(
			tabs,
			state.active
		)

		switch_tab(
			component,
			tabs,
			state,
			screen,
			(index - 2) % #tabs + 1
		)
	end

	if component.numbered ~= false then
		for index = 1, math.min(9, #tabs) do
			local target = index

			actions[tostring(index)] =
				function(_, screen)
					switch_tab(
						component,
						tabs,
						state,
						screen,
						target
					)
				end
		end
	end

	return actions
end

local function render_header(
	doc,
	component,
	tabs,
	state,
	actions
)
	local segments = {
		{ text = "  " },
	}

	local function flush()
		doc:segments(segments, {
			component = {
				actions = actions,
			},
		})

		segments = {
			{ text = "  " },
		}
	end

	local width = 2

	for index, tab in ipairs(tabs) do
		local active = tab.id == state.active

		local label = tab.label or tab.id

		if component.numbered ~= false then
			label = index .. " " .. label
		end

		label = active
			and "[ " .. label .. " ]"
			or "  " .. label .. "  "

		local label_width =
			vim.fn.strdisplaywidth(label)

		if width + label_width > doc.width
			and #segments > 1
		then
			flush()
			width = 2
		end

		segments[#segments + 1] = {
			text = label,
			color = active and "active" or "muted",
		}

		width = width + label_width
	end

	if #segments > 1 then
		flush()
	end
end

function M.render(doc, component, screen)
	assert(
		type(component.id) == "string",
		"Tabs require a string id"
	)

	local tabs = resolve(
		component.tabs,
		screen
	)

	assert(
		type(tabs) == "table" and #tabs > 0,
		"Tabs require at least one tab"
	)

	local ids = {}

	for _, tab in ipairs(tabs) do
		assert(
			type(tab.id) == "string",
			"Tab requires a string id"
		)

		assert(
			not ids[tab.id],
			"Duplicate tab id: " .. tab.id
		)

		ids[tab.id] = true
	end

	local state = screen:component_state(
		component.id,
		{
			active = component.active or tabs[1].id,
			positions = {},
		}
	)

	if not ids[state.active] then
		state.active = tabs[1].id
	end

	local actions = create_actions(
		component,
		tabs,
		state
	)

	render_header(
		doc,
		component,
		tabs,
		state,
		actions
	)

	doc:separator()

	local first = doc:add("", {
		id = component.id .. ":tab:" .. state.active,
	})

	local index = find_index(
		tabs,
		state.active
	)

	local active = tabs[index]

	-- Lazy require avoids circular imports.
	local renderer = require(
		"core.ui_v2.renderer"
	)

	renderer.render(
		doc,
		active.components or {},
		screen
	)

	-- Inherit tab actions in every content row.
	for row_index = first, #doc.lines do
		local row = doc.rows[row_index]

		if row then
			local source = row.component or {}

			row.component = vim.tbl_extend(
				"force",
				{},
				source,
				{
					actions = vim.tbl_extend(
						"force",
						{},
						actions,
						source.actions or {}
					),
				}
			)
		end
	end
end

return M
