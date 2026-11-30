local form = require("core.ui_v2.components.form")
local tabs = require("core.ui_v2.components.tabs")
local field_editor = require("core.ui_v2.components.field")

local M = {}

local function apply(screen, callback, ...)
	local ok, err = callback(...)

	if not ok then
		field_editor.notify(
			err or "Unable to update settings"
		)

		return false
	end

	if screen:valid() then
		screen:render()
	end

	return true
end

function M.category(doc, component, screen)
	local category = component.category
	local adapter = component.adapter

	local values = adapter.get()[category.id] or {}

	local defaults =
		component.defaults[category.id] or {}

	local actions = {
		R = function(_, current)
			field_editor.confirm(
				current,
				"Reset " .. category.label .. "?",
				function()
					apply(
						current,
						adapter.reset_category,
						category.id
					)
				end
			)
		end,

		X = function(_, current)
			field_editor.confirm(
				current,
				"Reset all settings?",
				function()
					apply(
						current,
						adapter.reset_all
					)
				end
			)
		end,
	}

	local interactive = {
		id = component.id,
		actions = actions,
	}

	doc:heading(category.label)

	if category.description then
		doc:add(
			"  " .. category.description,
			{ color = "muted" }
		)
	end

	doc:space()
	doc:separator()
	doc:space()

	for _, field in ipairs(category.options or {}) do
		form.render_field(
			doc,
			interactive,
			field,
			values[field.key],
			defaults[field.key],
			{
				change = function(item, value, current)
					apply(
						current,
						adapter.set,
						category.id,
						item.key,
						value
					)
				end,

				reset = function(item, current)
					apply(
						current,
						adapter.reset,
						category.id,
						item.key
					)
				end,
			}
		)
	end
end

function M.render(doc, component, screen)
	assert(
		type(component.id) == "string",
		"Settings require a string id"
	)

	local adapter = component.adapter

	assert(
		type(adapter) == "table",
		"Settings require an adapter"
	)

	for _, method in ipairs({
		"get",
		"set",
		"reset",
		"reset_category",
		"reset_all",
	}) do
		assert(
			type(adapter[method]) == "function",
			"Missing settings adapter method: " .. method
		)
	end

	if component.title then
		doc:heading(component.title)
	end

	doc:add(
		"  Changes are saved automatically",
		{ color = "muted" }
	)

	doc:space()

	local categories = {}

	for _, category in ipairs(component.categories or {}) do
		categories[#categories + 1] = {
			id = category.id,
			label = category.label,

			components = {
				{
					type = "settings_category",

					id = component.id
						.. ":"
						.. category.id,

					category = category,
					adapter = adapter,
					defaults = component.defaults or {},
				},
			},
		}
	end

	tabs.render(doc, {
		id = component.id .. ":categories",
		tabs = categories,
		active = component.active,
		numbered = component.numbered,
		keys = component.keys,
	}, screen)
end

return M
