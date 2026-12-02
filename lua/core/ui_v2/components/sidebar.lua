local document = require("core.ui_v2.document")

local M = {}

function M.render(doc, component, screen)
	local state = screen:component_state(
		component.id,
		{
			active = component.active,
		}
	)

	local items = component.items or {}

	if not state.active and items[1] then
		state.active = items[1].id
	end

	local function activate(selected, current)
		if state.active == selected.id then
			return
		end

		state.active = selected.id

		if component.on_change then
			component.on_change(
				selected,
				current
			)
		end

		current:render()
	end

	if component.title then
		doc:heading(component.title)
		doc:space(2)
	end

	for index, item in ipairs(items) do
		local active = state.active == item.id

		local prefix = active
			and " ▎ "
			or "   "

		local text = document.fit(
			prefix .. item.label,
			doc.width
		)

		doc:add(text, {
			id = component.id .. ":" .. item.id,

			data = item,
			selectable = true,

			color = active
				and "sidebar_active"
				or "text",

			component = {
				id = component.id,

				on_select = activate,

				on_cursor = component.auto_select
					and activate
					or nil,
			},
		})

		if index < #items then
			doc:space(component.spacing or 1)
		end
	end
end

return M
