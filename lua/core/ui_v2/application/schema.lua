local M = {}

local function expect(condition, path, message)
	if not condition then
		error(path .. ": " .. message, 0)
	end
end

local function optional(value, kind, path)
	expect(
		value == nil or type(value) == kind,
		path,
		"Expected " .. kind
	)
end

local function validate_id(id, path)
	expect(
		type(id) == "string" and id ~= "",
		path,
		"Expected non-empty string id"
	)
end

local function validate_provider(provider, path)
	if provider == nil then
		return
	end

	expect(
		type(provider) == "table",
		path,
		"Expected provider table"
	)

	expect(
		type(provider.load) == "function",
		path .. ".load",
		"Provider requires load function"
	)

	optional(
		provider.refresh,
		"function",
		path .. ".refresh"
	)

	optional(
		provider.dispose,
		"function",
		path .. ".dispose"
	)

	optional(
		provider.can_enter,
		"function",
		path .. ".can_enter"
	)

	local children = provider.children

	expect(
		children == nil
		or type(children) == "function"
		or type(children) == "string"
		or type(children) == "table",
		path .. ".children",
		"Invalid children resolver"
	)

	expect(
		provider.identity == nil
		or type(provider.identity) == "string"
		or type(provider.identity) == "function",
		path .. ".identity",
		"Invalid identity resolver"
	)

	optional(
		provider.async,
		"boolean",
		path .. ".async"
	)
end

local function validate_actions(actions, path)
	if actions == nil then
		return
	end

	expect(
		type(actions) == "table",
		path,
		"Expected actions table"
	)

	for key, action in pairs(actions) do
		local current = path .. "." .. tostring(key)

		expect(
			type(key) == "string" and key ~= "",
			current,
			"Invalid action key"
		)

		if type(action) ~= "function" then
			expect(
				type(action) == "table",
				current,
				"Invalid action"
			)

			expect(
				type(action.handler) == "function",
				current .. ".handler",
				"Action requires handler"
			)

			optional(
				action.async,
				"boolean",
				current .. ".async"
			)

			optional(
				action.refresh,
				"boolean",
				current .. ".refresh"
			)

			optional(
				action.confirm,
				"string",
				current .. ".confirm"
			)

			local targets = {
				selected = true,
				current = true,
				data = true,
				context = true,
			}

			expect(
				action.target == nil
				or targets[action.target],
				current .. ".target",
				"Invalid action target"
			)
		end
	end
end

local function validate_components(components, path)
	if type(components) == "function" then
		return
	end

	expect(
		type(components) == "table"
		and vim.islist(components),
		path,
		"Expected component list"
	)

	local ids = {}

	for index, component in ipairs(components) do
		local current = path .. "[" .. index .. "]"

		expect(
			type(component) == "table",
			current,
			"Expected component table"
		)

		expect(
			type(component.type) == "string",
			current .. ".type",
			"Component requires type"
		)

		if component.id ~= nil then
			validate_id(component.id, current .. ".id")

			expect(
				not ids[component.id],
				current .. ".id",
				"Duplicate component id"
			)

			ids[component.id] = true
		end
	end
end

local function validate_navigation(value, path)
	expect(
		value == nil
		or value == "free"
		or value == "selectable",
		path,
		"Expected free or selectable"
	)
end


local function validate_layout(layout, path)
	expect(
		type(layout) == "table",
		path,
		"Expected layout table"
	)

	expect(
		layout.type == "split",
		path .. ".type",
		"Expected split layout"
	)

	expect(
		layout.direction == nil
		or layout.direction == "horizontal"
		or layout.direction == "vertical",
		path .. ".direction",
		"Invalid layout direction"
	)

	expect(
		layout.ratio == nil
		or (
			type(layout.ratio) == "number"
			and layout.ratio > 0
			and layout.ratio < 1
		),
		path .. ".ratio",
		"Expected ratio between 0 and 1"
	)

	expect(
		type(layout.children) == "table"
		and #layout.children == 2,
		path .. ".children",
		"Split requires two panels"
	)

	local ids = {}

	for index, child in ipairs(layout.children) do
		local current =
			path .. ".children[" .. index .. "]"

		expect(
			type(child) == "table",
			current,
			"Expected panel table"
		)

		validate_id(child.id, current .. ".id")

		expect(
			not ids[child.id],
			current .. ".id",
			"Duplicate panel id"
		)

		ids[child.id] = true

		validate_components(
			child.components,
			current .. ".components"
		)

		validate_navigation(
			child.navigation,
			current .. ".navigation"
		)

		validate_actions(
			child.actions,
			current .. ".actions"
		)

		optional(
			child.on_cursor_change,
			"function",
			current .. ".on_cursor_change"
		)
	end

	expect(
		layout.active == nil or ids[layout.active],
		path .. ".active",
		"Unknown active panel"
	)
end

local function validate_tab(tab, path)
	expect(
		type(tab) == "table",
		path,
		"Expected tab table"
	)

	validate_id(tab.id, path .. ".id")

	optional(tab.label, "string", path .. ".label")

	validate_provider(tab.data, path .. ".data")

	validate_actions(tab.actions, path .. ".actions")

	if tab.layout then
		expect(
			tab.components == nil,
			path,
			"Tab cannot contain components and layout"
		)

		validate_layout(
			tab.layout,
			path .. ".layout"
		)
	else
		validate_components(
			tab.components,
			path .. ".components"
		)
	end
	validate_navigation(
		tab.navigation,
		path .. ".navigation"
	)
end

function M.validate(options)
	expect(
		type(options) == "table",
		"application",
		"Expected application options"
	)

	validate_navigation(
		options.navigation,
		"application.navigation"
	)

	optional(
		options.title,
		"string",
		"application.title"
	)

	expect(
		type(options.tabs) == "table"
		and vim.islist(options.tabs)
		and #options.tabs > 0,
		"application.tabs",
		"At least one tab is required"
	)

	local ids = {}

	for index, tab in ipairs(options.tabs) do
		local path = "application.tabs[" .. index .. "]"

		validate_tab(tab, path)

		expect(
			not ids[tab.id],
			path .. ".id",
			"Duplicate tab id"
		)

		ids[tab.id] = true
	end

	expect(
		options.active == nil or ids[options.active],
		"application.active",
		"Unknown initial tab"
	)

	validate_actions(
		options.actions,
		"application.actions"
	)

	return true
end

return M
