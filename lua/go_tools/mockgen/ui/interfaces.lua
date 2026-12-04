local preview = require(
	"go_tools.mockgen.ui.preview"
)

local M = {}

function M.id(entry)
	return entry.file .. ":" .. entry.name
end

function M.selected(state)
	local result = {}

	for _, entry in ipairs(state.entries) do
		if state.selected[M.id(entry)] then
			result[#result + 1] = entry
		end
	end

	return result
end

function M.components(state)
	local selected = M.selected(state)
	local packages = {}

	for _, entry in ipairs(state.entries) do
		packages[entry.directory] = true
	end

	local components = {
		{
			type = "heading",
			text = "PROJECT INTERFACES",
		},
		{
			type = "segments",
			items = {
				{
					text = "  Interfaces: ",
					color = "muted",
				},
				{
					text = tostring(#state.entries),
					color = "cyan",
				},
				{
					text = "  Packages: ",
					color = "muted",
				},
				{
					text = tostring(vim.tbl_count(packages)),
					color = "cyan",
				},
				{
					text = "  Selected: ",
					color = "muted",
				},
				{
					text = tostring(#selected),
					color = "green",
				},
			},
		},

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },
	}

	if state.loading then
		components[#components + 1] = {
			type = "text",
			text = "  Searching Go interfaces...",
			color = "yellow",
		}

		return components
	end

	if state.error then
		components[#components + 1] = {
			type = "text",
			text = "  " .. state.error,
			color = "red",
		}

		return components
	end

	components[#components + 1] = {
		type = "table",
		id = "mockgen_interfaces",

		rows = state.entries,
		row_id = M.id,

		sortable = true,
		filterable = true,
		row_separators = true,

		empty_text = "No interfaces found",

		columns = {
			{
				key = "selected",
				label = "SEL",

				width = 5,
				align = "center",
				color = "cyan",

				sortable = false,
				filterable = false,

				value = function(row)
					return state.selected[M.id(row)]
						and "[x]" or "[ ]"
				end,
			},
			{
				key = "name",
				label = "INTERFACE",
				flex = 2,
			},
			{
				key = "package",
				label = "PACKAGE",
				flex = 1,
			},
			{
				key = "methods",
				label = "METHODS",

				width = 9,
				align = "center",
			},
		},
	}

	return components
end

function M.tab(state, callbacks)
	return {
		id = "interfaces",
		label = "Interfaces",

		layout = {
			type = "split",

			direction = "horizontal",
			ratio = 0.5,
			gap = 1,

			active = "interfaces",

			children = {
				{
					id = "interfaces",
					navigation = "selectable",

					components = function()
						return M.components(state)
					end,

					on_cursor_change = function(
						entry, _, layout
					)
						if not entry
							or not entry.file
							or not entry.name then
							return
						end

						if state.preview == entry then
							return
						end

						state.preview = entry

						local panel =
							layout:panel("preview")

						if panel and panel:valid() then
							layout:render("preview")

							panel.window:set_cursor(
								1, 0
							)
						end
					end,

					actions = {
						["<CR>"] = {
							target = "selected",
							handler = callbacks.toggle,
						},
						o = {
							target = "selected",
							handler = callbacks.open_source,
						},
						a = {
							target = "selected",
							handler = callbacks.select_package,
						},
					},
				},

				{
					id = "preview",
					navigation = "selectable",

					wrap = false,

					components = function()
						return preview.components(state)
					end,
				},
			},
		},

		actions = {
			A = {
				handler = callbacks.clear_selection,
			},
			g = {
				handler = callbacks.configure_generation,
			},
			r = {
				handler = callbacks.scan,
			},
		},

		footer = function()
			return "Enter Select | H/L Focus"
				.. " | a Package | A Clear"
				.. " | o Source | g Configure"
				.. " | f Filter | s Sort | r Refresh"
				.. " | C Settings | q Close"
		end,
	}
end

return M
