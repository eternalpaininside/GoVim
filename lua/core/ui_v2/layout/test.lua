local M = {}

local ui = require("core.ui_v2")

function M.open()
	local active = "Detection"

	return ui.split({
		title = "Split Layout Test",

		width = 0.85,
		height = 0.80,

		ratio = 0.25,

		padding = 2,
		padding_y = 1,

		footer = "Tab Switch Focus | Enter Select"
			.. " | j/k Move | q Close",

		children = {
			{
				components = function(_, _, layout)
					return {
						{
							type = "sidebar",
							id = "categories",

							title = "CATEGORIES",
							spacing = 1,

							items = {
								{
									id = "detection",
									label = "Detection",
								},
								{
									id = "normalization",
									label = "Normalization",
								},
								{
									id = "scope",
									label = "Scope",
								},
								{
									id = "storage",
									label = "Storage",
								},
								{
									id = "appearance",
									label = "Appearance",
								},
							},

							on_change = function(item)
								active = item.label

								layout:panel(2):render()
							end,
						},
					}
				end,
			},
			{
				components = function()
					local components = {
						{
							type = "heading",
							text = active:upper(),
						},
						{ type = "space", count = 2 },
					}

					for i = 1, 100 do
						components[#components + 1] = {
							type = "text",

							text = "  "
								.. active
								.. " option "
								.. i,
						}
					end

					return components
				end,
			},
		},
	})
end

return M
