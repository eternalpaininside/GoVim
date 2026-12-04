local M = {}

local navigation = require("core.ui_v2.navigation")
local geometry = require("core.ui_v2.layout.geometry")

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

local function switch_tab(
	component, tabs, state, screen, index
)
	local target = tabs[index]

	if not target or not screen:valid() then
		return false
	end

	if target.id == state.active then
		return true
	end

	state.positions[state.active] =
		screen:save_view()

	if screen.layout then
		state.layouts[state.active] =
			screen.layout:save()

		screen:unmount_layout()
	end

	state.active = target.id

	screen:render()

	if component.on_change then
		component.on_change(target.id, screen)
	end

	if not screen.layout then
		local saved = state.positions[target.id]

		if saved then
			screen:restore_view(saved)
		else
			navigation.first(screen)
		end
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

local function render_layout(
	doc, component, tab, state, screen, actions
)
	local definition = tab.layout

	local size = screen.window:size()

	local top = #doc.lines

	local padding = {
		top = top,
		bottom = 0,
		left = 0,
		right = 0,
	}

	local area = geometry.inset({
		row = 0,
		col = 0,

		width = size.width,
		height = size.height,
	}, padding)

	local options = vim.tbl_extend(
		"force",
		{},
		definition,
		{
			padding = padding,
		}
	)

	local layout_actions = {}

	for key, callback in pairs(actions) do
		local action = callback

		layout_actions[key] = function()
			action(nil, screen)
			return true
		end
	end

	options.actions = vim.tbl_extend(
		"force",
		definition.actions or {},
		layout_actions
	)

	geometry.render_separator(
		doc,
		area,
		options
	)

	screen.pending_layout = {
		id = component.id .. ":" .. tab.id,
		options = options,
		saved = state.layouts[tab.id],
	}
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
		layouts = {},
	})

	state.layouts = state.layouts or {}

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

	if active.navigation then
		screen.options.navigation = active.navigation
	end

	if active.layout then
		render_layout(
			doc,
			component,
			active,
			state,
			screen,
			actions
		)
	else
		local renderer = require(
			"core.ui_v2.renderer"
		)

		renderer.render(
			doc,
			active.components or {},
			screen
		)
	end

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
