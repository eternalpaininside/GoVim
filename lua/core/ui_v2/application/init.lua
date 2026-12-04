local screen_engine = require("core.ui_v2.screen")

local schema = require("core.ui_v2.application.schema")
local binding = require("core.ui_v2.application.binding")
local provider_engine = require("core.ui_v2.application.provider")
local hierarchy_engine = require("core.ui_v2.application.hierarchy")
local action_engine = require("core.ui_v2.application.actions")
local navigation = require("core.ui_v2.navigation")

local Application = {}
Application.__index = Application

function Application:valid()
	return not self.closed
		and self.screen ~= nil
		and self.screen:valid()
end

function Application:render()
	if self:valid() then
		self.screen:render()
	end
end

function Application:active()
	if not self:valid() then
		return self.tabs[self.active_id]
	end

	local id = self.screen:active_tab("application")

	return self.tabs[id or self.active_id]
end

function Application:panel(id)
	if not self:valid() then
		return nil
	end

	return self.screen:panel(id)
end

function Application:active_screen()
	if not self:valid() then
		return nil
	end

	if self.screen.layout then
		local _, panel =
			self.screen.layout:active_panel()

		if panel and panel:valid() then
			return panel
		end
	end

	return self.screen
end

function Application:context(tab, selected)
	local provider = tab.provider
	local hierarchy = tab.hierarchy

	local context = vim.tbl_extend(
		"force",
		{},
		self.options.context or {}
	)

	context.application = self
	context.tab = tab.definition.id

	context.data = provider and provider.data
	if hierarchy then
		context.current = hierarchy.current
	else
		context.current = context.data
	end

	context.children = hierarchy
		and hierarchy:children()
		or {}

	context.breadcrumb = hierarchy
		and hierarchy:breadcrumb()
		or ""

	context.depth = hierarchy
		and hierarchy:depth()
		or 0

	context.selected = selected

	context.loading = provider
		and provider.loading
		or false

	context.error = provider and provider.error
	context.busy = tab.busy

	return context
end

function Application:load(tab, refresh)
	if not tab or not tab.provider then
		return
	end

	local provider = tab.provider
	local context = self:context(tab)

	local function complete(data, err)
		if self.closed then
			return
		end

		if not err and tab.hierarchy then
			if refresh then
				tab.hierarchy:replace(data)
			else
				tab.hierarchy:reset(data)
			end
		end

		self:render()
	end

	if refresh then
		provider:refresh(context, complete)
	else
		provider:load(context, complete)
	end

	self:render()
end

function Application:refresh(id)
	local tab = id and self.tabs[id]
		or self:active()

	self:load(tab, true)
end

function Application:switch(id)
	if not self:valid() or not self.tabs[id] then
		return false
	end

	return self.screen:switch_tab(
		"application",
		id
	)
end

function Application:enter(tab, node)
	if not tab.hierarchy then
		return false
	end

	local entered = tab.hierarchy:enter(
		node,
		self.screen:save_view()
	)

	if entered then
		self:render()
		navigation.first_selectable(self.screen)
	end

	return entered
end

function Application:back(tab)
	if not tab.hierarchy then
		return
	end

	local ok, position = tab.hierarchy:back()

	if not ok then
		return
	end

	self:render()

	if position then
		self.screen:restore_view(position)
	else
		self.screen:select_first()
	end
end

local function compile_columns(columns)
	local result = {}

	for _, source in ipairs(columns or {}) do
		local column = vim.tbl_extend(
			"force",
			{},
			source
		)

		if column.key and not column.value then
			column.value = binding.accessor(
				column.key
			)
		end

		if type(column.format) == "string" then
			local formatter = column.format

			column.format = function(value)
				return binding.format(
					value,
					formatter
				)
			end
		end

		result[#result + 1] = column
	end

	return result
end

local function compile_cards(component, context)
	local source = binding.resolve(
		component.source,
		context,
		{}
	)

	local items = {}

	for _, field in ipairs(component.fields or {}) do
		local value = binding.get(
			source,
			field.key,
			field.default
		)

		local color = field.color

		if type(color) == "function" then
			if value ~= nil then
				color = color(value, context)
			else
				color = "muted"
			end
		end

		items[#items + 1] = {
			label = field.label or field.key,

			value = binding.format(
				value,
				field.format,
				context
			),

			color = color,
			description = field.description,
		}
	end

	component.items = items
end

function Application:compile_component(source, tab, index)
	local context = self:context(tab)

	local component = vim.tbl_extend(
		"force",
		{},
		source
	)

	component.id = tab.definition.id
		.. ":"
		.. (source.id or tostring(index))

	if component.bind then
		for property, definition in pairs(component.bind) do
			component[property] = binding.resolve(
				definition,
				context
			)
		end
	end

	if component.type == "table" then
		if component.source then
			component.rows = binding.resolve(
				component.source,
				context,
				{}
			)
		end

		component.columns = compile_columns(
			component.columns
		)

		if tab.provider and not component.row_id then
			component.row_id = function(row, row_index)
				return tab.provider:identity(row)
					or index
			end
		end

		if component.hierarchical then
			local on_select = component.on_select

			component.on_select = function(row, screen)
				if self:enter(tab, row) then
					return
				end

				if on_select then
					on_select(row, screen)
				end
			end
		end
	elseif component.type == "cards" then
		if component.fields then
			compile_cards(component, context)
		end
	elseif component.source then
		local properties = {
			chart = "points",
			distribution = "items",
			progress = "value",
			text = "text",
			form = "values",
		}

		local property = properties[component.type]

		if property then
			component[property] = binding.resolve(
				component.source,
				context
			)
		end
	end

	local definitions = vim.tbl_extend(
		"force",
		{},
		self.options.actions or {},
		tab.definition.actions or {},
		source.actions or {}
	)

	component.actions = action_engine.compile(
		definitions,
		self,
		tab
	)

	if tab.hierarchy then
		component.actions["<BS>"] = function()
			self:back(tab)
		end
	end

	if tab.provider and not component.actions.r then
		component.actions.r = function()
			self:load(tab, true)
		end
	end

	return component
end

function Application:components(tab)
	local context = self:context(tab)
	local result = {}

	if context.loading then
		result[#result + 1] = {
			type = "text",
			text = "  Loading data...",
			color = "yellow",
		}
	end

	if context.busy then
		result[#result + 1] = {
			type = "text",
			text = "  Executing action...",
			color = "yellow",
		}
	end

	if context.error then
		result[#result + 1] = {
			type = "text",
			text = "  " .. context.error:gsub("\n", " "),
			color = "red",
		}
	end

	if tab.provider and not tab.provider.loaded then
		local message = "  Waiting for data..."

		if context.loading then
			message = "  Loading data..."
		elseif context.error then
			message = "  Data unavailable. Press r to retry."
		end

		return {
			self:compile_component({
				type = "text",
				id = "loading",
				text = message,
				color = context.error and "red" or "muted",
				selectable = true,
			}, tab, 1),
		}
	end

	local components = tab.definition.components

	if type(components) == "function" then
		components = components(context)
	end

	for index, source in ipairs(components) do
		result[#result + 1] =
			self:compile_component(
				source,
				tab,
				index
			)
	end

	-- Гарантируем доступность действий даже
	-- при отсутствии данных.
	if #result == 0 then
		result[1] = self:compile_component({
			type = "text",
			text = "  No data",
			color = "muted",
			selectable = true,
		}, tab, 1)
	end

	return result
end

function Application:activate(id)
	self.active_id = id

	local tab = self.tabs[id]

	if not tab then
		return
	end

	if tab.provider
		and not tab.provider.loaded
		and not tab.provider.loading then
		self:load(tab, false)
	end
end

function Application:footer()
	local tab = self:active()

	if not tab then
		return ""
	end

	local footer = tab.definition.footer
		or self.options.footer
		or "Tab Switch | r Refresh | q Close"

	if type(footer) == "function" then
		return footer(self:context(tab))
	end

	return footer
end

function Application:cleanup()
	if self.closed then
		return
	end

	self.closed = true

	for _, tab in pairs(self.tabs) do
		if tab.provider then
			tab.provider:close(
				self:context(tab)
			)
		end
	end

	if self.options.on_close then
		self.options.on_close(self)
	end
end

function Application:close()
	if self:valid() then
		self.screen:close()
	else
		self:cleanup()
	end
end

function Application:dispatch(key)
	local tab = self:active()

	if not tab then
		return false
	end

	local current = self:active_screen()
	local row = current and current:selected()
	local definition = (tab.definition.actions or {})[key]
		or (self.options.actions or {})[key]

	if definition then
		action_engine.execute(
			definition,
			self,
			tab,
			row and row.data
		)

		return true
	end

	if key == "r" and tab.provider then
		self:load(tab, true)
		return true
	elseif key == "<BS>" and tab.hierarchy then
		self:back(tab)
		return true
	end

	return false
end

function Application:create_actions()
	local keys = {
		r = true,
		["<BS>"] = true,
	}

	for key in pairs(self.options.actions or {}) do
		keys[key] = true
	end

	for _, tab in pairs(self.tabs) do
		for key in pairs(tab.definition.actions or {}) do
			keys[key] = true
		end
	end

	local actions = {}

	for key in pairs(keys) do
		local action_key = key

		actions[action_key] = function()
			return self:dispatch(action_key)
		end
	end

	return actions
end

function Application:compile_layout(tab)
	local definition = tab.definition.layout

	local layout = vim.tbl_extend(
		"force",
		{},
		definition
	)

	layout.children = {}

	layout.actions = self:create_actions()

	for _, source in ipairs(definition.children) do
		local child = source

		local panel = vim.tbl_extend(
			"force",
			{},
			child
		)

		panel.components = function()
			local context = self:context(tab)

			local components = child.components

			if type(components) == "function" then
				components = components(context)
			end

			local result = {}

			for index, item in ipairs(components) do
				local component =
					self:compile_component(
						item,
						tab,
						index
					)

				local definitions = vim.tbl_extend(
					"force",
					{},
					self.options.actions or {},
					tab.definition.actions or {},
					child.actions or {},
					item.actions or {}
				)

				local compiled =
					action_engine.compile(
						definitions,
						self,
						tab
					)

				component.actions = vim.tbl_extend(
					"force",
					component.actions or {},
					compiled
				)

				result[#result + 1] = component
			end

			return result
		end

		panel.actions = {}

		for key, action_definition in pairs(
			child.actions or {}
		) do
			local action = action_definition

			panel.actions[key] = function(current)
				local row = current:selected()

				action_engine.execute(
					action,
					self,
					tab,
					row and row.data
				)

				return true
			end
		end

		if child.on_cursor_change then
			panel.on_cursor_change = function(
				row, current, controller
			)
				child.on_cursor_change(
					row and row.data,
					self:context(
						tab,
						row and row.data
					),
					controller,
					current
				)
			end
		end

		layout.children[#layout.children + 1] =
			panel
	end

	return layout
end

function Application:open()
	local tabs = {}

	for _, definition in ipairs(self.options.tabs) do
		local tab = self.tabs[definition.id]

		local item = {
			id = definition.id,
			label = definition.label,

			navigation = definition.navigation
				or self.options.navigation
				or "free",
		}

		if definition.layout then
			item.layout = self:compile_layout(tab)
		else
			item.components = function()
				return self:components(tab)
			end
		end

		tabs[#tabs + 1] = item
	end


	self.screen = screen_engine.open({
		title = self.options.title,
		width = self.options.width,
		height = self.options.height,
		filetype = self.options.filetype,

		actions = self:create_actions(),

		footer = function()
			return self:footer()
		end,

		components = {
			{
				type = "tabs",
				id = "application",
				active = self.active_id,
				tabs = tabs,

				on_change = function(id)
					self:activate(id)
				end,
			},
		},

		on_close = function()
			self:cleanup()
		end,
	})

	self:activate(self.active_id)
	if not self.screen.layout then
		self.screen:select_first()
	end

	return self
end

local M = {}

function M.open(options)
	schema.validate(options)

	local application = setmetatable({
		options = options,
		tabs = {},
		active_id = options.active
			or options.tabs[1].id,

		closed = false,
	}, Application)

	for _, definition in ipairs(options.tabs) do
		local tab = {
			definition = definition,
			busy = false,
		}

		if definition.data then
			tab.provider = provider_engine.new(
				definition.data
			)

			if definition.data.children then
				tab.hierarchy = hierarchy_engine.new(
					tab.provider
				)
			end
		end

		application.tabs[definition.id] = tab
	end

	return application:open()
end

function Application:replace_data(id, data)
	local tab = self.tabs[id]

	if not tab or not tab.provider then
		return false
	end

	tab.provider:cancel()

	tab.provider.data = data
	tab.provider.loaded = true
	tab.provider.error = nil

	if tab.hierarchy then
		tab.hierarchy:reset(data)
	end

	self:render()

	if self:valid() and self:active() == tab then
		self.screen:select_first()
	end

	return true
end

return M
