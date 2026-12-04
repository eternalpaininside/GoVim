local text = require("core.ui_v2.components.text")
local table_component = require("core.ui_v2.components.table")
local tabs = require("core.ui_v2.components.tabs")
local cards = require("core.ui_v2.components.cards")
local chart = require("core.ui_v2.components.chart")
local progress = require("core.ui_v2.components.progress")
local form = require("core.ui_v2.components.form")
local settings = require("core.ui_v2.components.settings")
local sidebar = require("core.ui_v2.components.sidebar")
local code = require("core.ui_v2.components.code")

local M = {}

local registry = {}

function M.register(name, render)
	assert(
		type(name) == "string",
		"Component name must be a string"
	)

	assert(
		type(render) == "function",
		"Component renderer must be a function"
	)

	registry[name] = render
end

function M.resolve(value, state, screen)
	if type(value) == "function" then
		return value(state, screen)
	end

	return value
end

function M.render(document, components, screen)
	local state = screen.state

	components = M.resolve(
		components,
		state,
		screen
	)

	assert(
		type(components) == "table",
		"Components must be a table"
	)

	for _, source in ipairs(components) do
		assert(
			type(source) == "table",
			"Invalid component"
		)

		local visible = M.resolve(
			source.visible,
			state,
			screen
		)

		if visible ~= false then
			local component = {}

			for key, value in pairs(source) do
				component[key] = value
			end

			component.text = M.resolve(
				source.text,
				state,
				screen
			)

			local render = registry[component.type]

			assert(
				render,
				"Unknown UI component: "
				.. tostring(component.type)
			)

			render(document, component, screen)
		end
	end
end

M.register("text", text.text)
M.register("heading", text.heading)
M.register("space", text.space)
M.register("separator", text.separator)
M.register("segments", text.segments)

M.register("table", table_component.render)
M.register("tabs", tabs.render)
M.register("cards", cards.render)
M.register("chart", chart.render)
M.register("progress", progress.progress)
M.register("distribution", progress.distribution)

M.register("form", form.render)
M.register("settings", settings.render)
M.register("settings_category", settings.category)
M.register("sidebar", sidebar.render)
M.register("code", code.render)

return M
