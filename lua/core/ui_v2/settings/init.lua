local M = {}

local split = require("core.ui_v2.layout.split")

function M.open(options)
	assert(
		type(options) == "table",
		"Settings options are required"
	)

	local categories = options.categories or {}
	local adapter = options.adapter
	local defaults = options.defaults or {}

	assert(
		#categories > 0,
		"Settings require at least one category"
	)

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

	local category_index = {}
	local items = {}

	for _, category in ipairs(categories) do
		category_index[category.id] = category

		items[#items + 1] = {
			id = category.id,
			label = category.label,
		}
	end

	local active = options.active

	if not category_index[active] then
		active = categories[1].id
	end

	return split.open({
		filetype = "govim-settings-sidebar",
		navigation = "selectable",

		title = options.title or "Settings",

		width = options.width or 0.90,
		height = options.height or 0.85,

		ratio = options.ratio or 0.25,

		padding = 2,
		padding_y = 1,

		active = 1,

		footer = "Tab Focus | Enter Select/Edit"
			.. " | r Reset | R Reset category"
			.. " | X Reset all | Auto-save | q Close",

		children = {
			{
				filetype = "govim-settings-sidebar",
				navigation = "selectable",

				components = function(_, _, layout)
					return {
						{
							type = "sidebar",
							id = "settings_categories",

							title = "CATEGORIES",

							items = items,
							active = active,

							spacing = 1,
							auto_select = true,

							on_change = function(item)
								if active == item.id then
									return
								end

								active = item.id

								local content = layout:panel(2)

								if content and content:valid() then
									content:render()
									content:select_first()
								end
							end,
						}, }
				end,
			},
			{
				filetype = "govim-settings-content",
				navigation = "selectable",

				components = function()
					return {
						{
							type = "settings_category",

							id = "settings:" .. active,

							category = category_index[active],
							adapter = adapter,
							defaults = defaults,
						},
					}
				end,
			},
		},
	})
end

return M
