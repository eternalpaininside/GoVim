local preview = require(
	"go_tools.mockgen.ui.preview"
)
local packages = require(
	"go_tools.mockgen.ui.packages"
)

local M = {}

function M.id(entry)
	return entry.file .. ":" .. entry.name
end

function M.selected(state)
	local result = {}

	for _, entry in pairs(state.selected) do
		result[#result + 1] = entry
	end

	table.sort(result, function(a, b)
		return M.id(a) < M.id(b)
	end)

	return result
end

local function source_selector(state)
	local items = {}

	for _, source in ipairs({
		{ id = "project",    label = "P Project" },
		{ id = "stdlib",     label = "S Standard Library" },
		{ id = "dependency", label = "D Dependencies" },
	}) do
		items[#items + 1] = {
			text = "  " .. source.label .. "  ",

			color = state.origin == source.id
				and "cyan"
				or "muted",
		}
	end

	return {
		type = "segments",
		items = items,
	}
end

local function get_title(state)
	if state.origin == "project" then
		return "PROJECT INTERFACES"
	end

	if state.view == "interfaces" then
		return state.package or "PACKAGE INTERFACES"
	end

	if state.origin == "stdlib" then
		return "STANDARD LIBRARY"
	end

	return "DEPENDENCIES"
end

function M.components(state)
	local selected = M.selected(state)
	local packages_set = {}

	for _, entry in ipairs(state.entries) do
		packages_set[entry.directory] = true
	end

	local components = {
		source_selector(state),

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		{
			type = "heading",
			text = get_title(state),
		}, {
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
				text = tostring(
					state.view == "packages"
					and #state.packages
					or vim.tbl_count(packages_set)
				),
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
			text = state.view == "packages"
				and "  Discovering Go packages..."
				or "  Searching Go interfaces...",
			color = "yellow",
		}

		return components
	end

	if state.view == "packages" then
		vim.list_extend(
			components,
			packages.components(state)
		)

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
							handler = callbacks.enter,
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
			P = {
				handler = function()
					return callbacks.switch_origin("project")
				end,
			},
			S = {
				handler = function()
					return callbacks.switch_origin("stdlib")
				end,
			},
			D = {
				handler = function()
					return callbacks.switch_origin("dependency")
				end,
			},
			["<BS>"] = {
				handler = callbacks.back,
			},
			A = {
				handler = callbacks.clear_selection,
			},
			g = {
				handler = callbacks.configure_generation,
			},
			r = {
				handler = callbacks.refresh,
			},
		},

		footer = function()
			local enter = state.view == "packages"
				and "Enter Open"
				or "Enter Select"

			return enter
				.. " | P/S/D Source"
				.. " | BS Back | H/L Focus"
				.. " | a Package | A Clear"
				.. " | o Source | g Configure"
				.. " | f Filter | s Sort | r Refresh"
				.. " | C Settings | q Close"
		end,
	}
end

return M
