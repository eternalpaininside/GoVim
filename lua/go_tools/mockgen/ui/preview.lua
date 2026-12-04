local M = {}

function M.components(state)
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
		field("Package", entry.package),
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
