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
end

local function switch_tab(component, tabs, state, screen, index)
	local target = tabs[index]

	if not target or not screen:valid() then
		return false
	end

	if target.id == state.active then
		return true
	end

	state.positions[state.active] = screen:save_view()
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

		for _, candidate in ipairs(screen.document.selectable) do
			if row and candidate > row then
				selected = candidate
				break
			end
		end

		screen.window:set_cursor(selected or row or 1, 0)
	end

	if component.on_change then
		component.on_change(target.id, screen)
	end

	return true
end

local function get_keys(component)
	return vim.tbl_extend("force", {
		next = "<Tab>",
		previous = "<S-Tab>",
		prefix = "",
	}, component.keys or {})
end

local function create_actions(component, tabs, state)
	local actions = {}
	local keys = get_keys(component)

	if keys.next then
		actions[keys.next] = function(_, screen)
			local index = find_index(tabs, state.active) or 1

			switch_tab(
				component,
				tabs,
				state,
				screen,
				index % #tabs + 1
			)
		end
	end

	if keys.previous then
		actions[keys.previous] = function(_, screen)
			local index = find_index(tabs, state.active) or 1

			switch_tab(
				component,
				tabs,
				state,
				screen,
				(index - 2) % #tabs + 1
			)
		end
	end

	if component.numbered ~= false then
		for index = 1, math.min(9, #tabs) do
			local target = index
			local key = keys.prefix .. tostring(index)

			actions[key] = function(_, screen)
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

local function render_header(doc, component, tabs, state, actions)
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
	local keys = get_keys(component)

	for index, tab in ipairs(tabs) do
		local active = tab.id == state.active
		local label = tab.label or tab.id

		if component.numbered ~= false then
			label = keys.prefix .. index .. " " .. label
		end

		label = active
			and "[ " .. label .. " ]"
			or "  " .. label .. "  "

		local label_width = vim.fn.strdisplaywidth(label)

		if width + label_width > doc.width and #segments > 1 then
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

function M.switch(screen, id, target)
	local controller = screen.tab_controllers
		and screen.tab_controllers[id]

	if not controller then
		return false
	end

	return controller.switch(target)
end

function M.active(screen, id)
	local state = screen.components_state[id]

	return state and state.active or nil
end

function M.render(doc, component, screen)
	assert(
		type(component.id) == "string",
		"Tabs require a string id"
	)

	local tabs = resolve(component.tabs, screen)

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

	local state = screen:component_state(component.id, {
		active = component.active or tabs[1].id,
		positions = {},
	})

	if not ids[state.active] then
		state.active = tabs[1].id
	end

	screen.tab_controllers[component.id] = {
		switch = function(target)
			local index = find_index(tabs, target)

			if not index then
				return false
			end

			return switch_tab(
				component,
				tabs,
				state,
				screen,
				index
			)
		end,
	}

	local actions = create_actions(
		component,
		tabs,
		state
	)

	local first = #doc.lines + 1

	render_header(
		doc,
		component,
		tabs,
		state,
		actions
	)

	doc:separator()

	doc:add("", {
		id = component.id .. ":tab:" .. state.active,
	})

	local index = find_index(tabs, state.active)
	local active = tabs[index]

	local renderer = require("core.ui_v2.renderer")

	renderer.render(
		doc,
		active.components or {},
		screen
	)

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
