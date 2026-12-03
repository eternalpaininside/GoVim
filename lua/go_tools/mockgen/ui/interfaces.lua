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

function M.is_available(state, entry)
	local first = M.selected(state)[1]

	if not first then
		return true
	end

	return entry.directory == first.directory
		and entry.package == first.package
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
				{ text = "  Interfaces: ", color = "muted" },
				{
					text = tostring(#state.entries),
					color = "cyan",
				},
				{ text = "    Packages: ", color = "muted" },
				{
					text = tostring(vim.tbl_count(packages)),
					color = "cyan",
				},
				{ text = "    Selected: ", color = "muted" },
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

	if #selected > 0 then
		table.insert(components, 3, {
			type = "segments",
			items = {
				{
					text = "  Selected package: ",
					color = "muted",
				},
				{
					text = selected[1].package,
					color = "cyan",
				},
			},
		})

		table.insert(components, 4, {
			type = "text",
			text = "  Only interfaces from the same package"
				.. " can be selected.",
			color = "yellow",
		})
	end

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
				sortable = false,
				filterable = false,

				value = function(row)
					if state.selected[M.id(row)] then
						return "[x]"
					end

					if not M.is_available(state, row) then
						return "[-]"
					end

					return "[ ]"
				end,

				color = function(_, row)
					return M.is_available(state, row)
						and "cyan" or "muted"
				end,
			},
			{
				key = "name",
				label = "INTERFACE",
				flex = 2,
				color = function(_, row)
					return M.is_available(state, row)
						and "text" or "muted"
				end,
			},
			{
				key = "package",
				label = "PACKAGE",
				flex = 1,
				color = function(_, row)
					return M.is_available(state, row)
						and "text" or "muted"
				end,
			},
			{
				key = "methods",
				label = "METHODS",
				width = 9,
				align = "center",
				color = function(_, row)
					return M.is_available(state, row)
						and "text" or "muted"
				end,
			},
			{
				key = "file",
				label = "SOURCE",
				flex = 3,

				format = function(value)
					local prefix = state.root .. "/"

					if value:sub(1, #prefix) == prefix then
						return value:sub(#prefix + 1)
					end

					return value
				end,
				color = function(_, row)
					return M.is_available(state, row)
						and "text" or "muted"
				end,
			},
			{
				key = "row",
				label = "LINE",
				width = 7,
				align = "center",

				format = function(value)
					return value + 1
				end,
				color = function(_, row)
					return M.is_available(state, row)
						and "text" or "muted"
				end,
			},
		},
	}

	return components
end

function M.tab(state, callbacks)
	return {
		id = "interfaces",
		label = "Interfaces",
		navigation = "selectable",

		components = function()
			return M.components(state)
		end,

		actions = {
			["<Space>"] = {
				target = "selected",
				handler = callbacks.toggle,
			},
			["<CR>"] = {
				target = "selected",
				handler = callbacks.open_source,
			},
			a = {
				target = "selected",
				handler = callbacks.select_package,
			},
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
			return "Space Select | a Package | A Clear"
				.. " | Enter Source | g Configure"
				.. " | f Filter | s Sort | r Refresh"
				.. " | C Settings | q Close"
		end,
	}
end

return M
