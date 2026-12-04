local M = {}

function M.components(state)
	return {
		{
			type = "table",
			id = "mockgen_packages",

			rows = state.packages,

			row_id = function(row)
				return row.import_path
			end,

			sortable = true,
			filterable = true,
			row_separators = true,

			empty_text = "No packages found",

			columns = {
				{
					key = "import_path",
					label = "IMPORT PATH",
					flex = 1,
				},
				{
					key = "selected",
					label = "SEL",

					width = 5,
					align = "center",

					sortable = false,
					filterable = false,

					value = function(row)
						local count = 0

						for _, entry in pairs(
							state.selected
						) do
							if entry.import_path
								== row.import_path then
								count = count + 1
							end
						end

						return count > 0
							and tostring(count)
							or "-"
					end,
				},
			},
		},
	}
end

return M
