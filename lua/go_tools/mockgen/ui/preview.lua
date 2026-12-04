local M = {}


local function browser_components(state)
	local components = {
		{
			type = "heading",
			text = "PACKAGE BROWSER",
		},

		{ type = "space" },

		{
			type = "text",
			text = "  Select a package to load its interfaces.",
			color = "muted",
		},

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		{
			type = "heading",
			text = "SELECTED INTERFACES",
		},

		{ type = "space" },
	}

	local selected = {}

	for _, entry in pairs(state.selected) do
		selected[#selected + 1] = entry
	end

	table.sort(selected, function(a, b)
		local left = (a.import_path or a.directory)
			.. ":" .. a.name

		local right = (b.import_path or b.directory)
			.. ":" .. b.name

		return left < right
	end)

	if #selected == 0 then
		components[#components + 1] = {
			type = "text",
			text = "  No interfaces selected",
			color = "muted",
		}

		return components
	end

	for _, entry in ipairs(selected) do
		components[#components + 1] = {
			type = "segments",
			items = {
				{
					text = "  [x] ",
					color = "green",
				},
				{
					text = entry.package .. ".",
					color = "muted",
				},
				{
					text = entry.name,
					color = "cyan",
				},
			},
		}
	end

	return components
end

function M.components(state)
	if state.view == "packages" then
		return browser_components(state)
	end

	local components = {
		{
			type = "heading",
			text = "INTERFACE PREVIEW",
		},
		{ type = "space" },
	}

	local entry = state.preview

	if state.loading then
		components[#components + 1] = {
			type = "text",
			text = "  Searching interfaces...",
			color = "muted",
		}

		return components
	end

	if not entry or state.error then
		components[#components + 1] = {
			type = "text",
			text = "  No interface selected",
			color = "muted",
		}

		return components
	end

	local source = vim.fs.relpath(
		state.root,
		entry.file
	) or entry.file

	local function field(label, value)
		return {
			type = "segments",
			items = {
				{
					text = "  " .. label .. ": ",
					color = "muted",
				},
				{
					text = tostring(value),
					color = "cyan",
				},
			},
		}
	end

	vim.list_extend(components, {
		field("Interface", entry.name),
		field("Origin", entry.origin or "project"),
		field("Package", entry.package),
		field("Import", entry.import_path or "-"),
		field("Methods", entry.methods),
		field("Source", source),
		field("Line", entry.row + 1),

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		{
			type = "heading",
			text = "DECLARATION",
		},

		{ type = "space" },
	})

	local declaration = entry.declaration
		or entry.name .. " interface {}"

	if not declaration:match("^%s*type%s+") then
		declaration = "type " .. declaration
	end

	components[#components + 1] = {
		type = "code",
		id = "interface_declaration",
		selectable = true,

		language = "go",
		line_numbers = true,

		start_line = entry.row + 1,

		text = declaration:gsub("\t", "    "),
	}

	return components
end

return M
