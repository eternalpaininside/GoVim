local document = require("core.ui_v2.document")
local field_editor = require("core.ui_v2.components.field")

local M = {}

local function resolve(value, screen)
	if type(value) == "function" then
		return value(screen.state, screen)
	end

	return value
end

local function defaults(fields)
	local result = {}

	for _, field in ipairs(fields) do
		result[field.key] = vim.deepcopy(field.default)
	end

	return result
end

local function value_color(field, value, modified)
	if modified then
		return "yellow"
	end

	if field_editor.kind(field, value) == "boolean" then
		return value and "green" or "red"
	end

	return "cyan"
end

local function wrap(text, width)
	local result = {}
	local line = ""

	width = math.max(1, width)

	for word in tostring(text):gmatch("%S+") do
		local candidate = line == ""
			and word
			or line .. " " .. word

		if document.width(candidate) > width
			and line ~= ""
		then
			result[#result + 1] = line
			line = word
		else
			line = candidate
		end
	end

	if line ~= "" then
		result[#result + 1] = line
	end

	return result
end

function M.render_field(
	doc,
	component,
	field,
	value,
	default,
	callbacks
)
	local modified = not vim.deep_equal(
		value,
		default
	)

	local formatted = field_editor.format(
		field,
		value
	)

	if modified then
		formatted = formatted .. " *"
	end

	local available = math.max(
		2,
		doc.width - 6
	)

	local value_width = math.max(
		1,
		math.min(
			math.floor(available * 0.45),
			document.width(formatted)
		)
	)

	local label_width = math.max(
		1,
		available - value_width
	)

	local actions = vim.tbl_extend(
		"force",
		{},
		component.actions or {},
		{
			r = function(_, screen)
				callbacks.reset(field, screen)
			end,
		}
	)

	local interactive = {
		actions = actions,

		on_select = function(_, screen)
			field_editor.edit(
				field,
				value,
				screen,
				function(new_value)
					callbacks.change(
						field,
						new_value,
						screen
					)
				end
			)
		end,
	}

	doc:segments({
		{ text = "  " },
		{
			text = document.fit(
				field.label or field.key,
				label_width
			),
			color = "text",
		},
		{ text = "  " },
		{
			text = document.fit(
				formatted,
				value_width,
				"right"
			),
			color = value_color(
				field,
				value,
				modified
			),
		},
	}, {
		id = component.id .. ":field:" .. field.key,
		selectable = true,
		data = field,
		component = interactive,
	})

	if field.description then
		for _, line in ipairs(
			wrap(field.description, doc.width - 6)
		) do
			doc:add(
				"    " .. document.fit(
					line,
					math.max(1, doc.width - 6)
				),
				{ color = "muted" }
			)
		end
	end

	if modified then
		doc:add(
			"    Default: "
			.. document.fit(
				field_editor.format(field, default),
				math.max(1, doc.width - 15)
			),
			{ color = "muted" }
		)
	end

	doc:space()
end

local function submit(component, fields, state, screen)
	for _, field in ipairs(fields) do
		local valid, err = field_editor.validate(
			field,
			state.values[field.key]
		)

		if not valid then
			field_editor.notify(
				(field.label or field.key)
				.. ": "
				.. (err or "Invalid value")
			)

			return
		end
	end

	if component.on_submit then
		component.on_submit(
			vim.deepcopy(state.values),
			screen
		)
	end
end

function M.render(doc, component, screen)
	assert(
		type(component.id) == "string",
		"Form requires a string id"
	)

	local fields = resolve(
		component.fields,
		screen
	) or {}

	local initial = resolve(
		component.values,
		screen
	) or {}

	local default_values = defaults(fields)

	local state = screen:component_state(
		component.id,
		{
			values = vim.tbl_extend(
				"force",
				vim.deepcopy(default_values),
				vim.deepcopy(initial)
			),
		}
	)

	local function change(field, value, current)
		if component.on_change then
			local ok, err = component.on_change(
				field.key,
				value,
				current
			)

			if ok == false then
				field_editor.notify(
					err or "Unable to update value"
				)

				return
			end
		end

		state.values[field.key] = vim.deepcopy(value)

		current:render()
	end

	local actions = vim.tbl_extend(
		"force",
		{},
		component.actions or {},
		{
			R = function(_, current)
				field_editor.confirm(
					current,
					"Reset form?",
					function()
						if component.on_reset_all then
							local ok, err =
								component.on_reset_all(current)

							if ok == false then
								field_editor.notify(
									err or "Reset failed"
								)
								return
							end
						end

						state.values = vim.deepcopy(
							default_values
						)

						current:render()
					end
				)
			end,
		}
	)

	if component.on_submit then
		actions.g = function(_, current)
			submit(component, fields, state, current)
		end
	end

	local interactive = vim.tbl_extend(
		"force",
		{},
		component,
		{ actions = actions }
	)

	if component.title then
		doc:heading(component.title)
		doc:separator()
		doc:space()
	end

	for _, field in ipairs(fields) do
		M.render_field(
			doc,
			interactive,
			field,
			state.values[field.key],
			default_values[field.key],
			{
				change = change,

				reset = function(item, current)
					change(
						item,
						default_values[item.key],
						current
					)
				end,
			}
		)
	end

	if component.on_submit then
		doc:separator()

		doc:add(
			"  [ " .. (component.submit_label or "Submit") .. " ]",
			{
				id = component.id .. ":submit",
				color = "green",
				selectable = true,

				component = {
					actions = actions,

					on_select = function(_, current)
						submit(
							component,
							fields,
							state,
							current
						)
					end,
				},
			}
		)
	end
end

return M
