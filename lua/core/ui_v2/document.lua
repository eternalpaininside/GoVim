local theme = require("core.ui_v2.theme")

local M = {}
local Document = {}

Document.__index = Document

local namespace = vim.api.nvim_create_namespace(
	"GoVimV2_Document"
)

function M.width(text)
	return vim.fn.strdisplaywidth(
		tostring(text or "")
	)
end

function M.fit(value, width, align)
	local text = tostring(value or "")

	if width <= 0 then
		return ""
	end

	if M.width(text) > width then
		local result = ""
		local count = vim.fn.strchars(text)

		for i = 0, count - 1 do
			local char = vim.fn.strcharpart(
				text,
				i,
				1
			)

			if M.width(result .. char) > width - 1 then
				break
			end

			result = result .. char
		end

		text = result .. "…"
	end

	local padding = string.rep(
		" ",
		math.max(0, width - M.width(text))
	)

	if align == "right" then
		return padding .. text
	end

	if align == "center" then
		local left = math.floor(#padding / 2)

		return string.rep(" ", left)
			.. text
			.. string.rep(" ", #padding - left)
	end

	return text .. padding
end

function M.new(width)
	assert(
		type(width) == "number" and width > 0,
		"Document requires a positive width"
	)

	return setmetatable({
		width = math.floor(width),

		lines = {},
		marks = {},

		rows = {},
		ids = {},
		selectable = {},
	}, Document)
end

function Document:highlight(row, first, last, color)
	if not color or last <= first then
		return
	end

	self.marks[#self.marks + 1] = {
		row = row - 1,
		first = first,
		last = last,
		color = color,
	}
end

function Document:highlight_group(
	row, first, last, group, priority
)
	if not group or last <= first then
		return
	end

	self.marks[#self.marks + 1] = {
		row = row - 1,
		first = first,
		last = last,

		hl_group = group,
		priority = priority or 100,
	}
end

function Document:add(text, options)
	options = options or {}

	text = tostring(text or "")

	assert(
		not text:find("\n", 1, true),
		"Document:add expects a single line"
	)

	local row = #self.lines + 1

	self.lines[row] = text

	if options.color then
		self:highlight(
			row,
			0,
			#text,
			options.color
		)
	end

	if options.id ~= nil then
		assert(
			self.ids[options.id] == nil,
			"Duplicate document row id: "
			.. tostring(options.id)
		)

		self.ids[options.id] = row
	end

	if options.selectable then
		self.selectable[#self.selectable + 1] = row
	end

	self.rows[row] = {
		id = options.id,
		data = options.data,
		component = options.component,
		selectable = options.selectable == true,
	}

	return row
end

function Document:segments(segments, options)
	local parts = {}

	for _, segment in ipairs(segments) do
		parts[#parts + 1] = tostring(
			segment.text or ""
		)
	end

	local row = self:add(
		table.concat(parts),
		options
	)

	local offset = 0

	for index, segment in ipairs(segments) do
		local text = parts[index]

		self:highlight(
			row,
			offset,
			offset + #text,
			segment.color
		)

		offset = offset + #text
	end

	return row
end

function Document:space(count)
	for _ = 1, count or 1 do
		self:add("")
	end
end

function Document:separator(color)
	self:add(
		string.rep("─", self.width),
		{ color = color or "separator" }
	)
end

function Document:heading(text)
	self:add(
		"  " .. tostring(text),
		{ color = "heading" }
	)
end

function Document:get_row(row)
	return self.rows[row]
end

function Document:find(id)
	return self.ids[id]
end

function Document:first_selectable()
	return self.selectable[1]
end

function Document:render(buf)
	assert(
		vim.api.nvim_buf_is_valid(buf),
		"Cannot render into an invalid buffer"
	)

	vim.bo[buf].modifiable = true

	local ok, err = xpcall(function()
		vim.api.nvim_buf_clear_namespace(
			buf,
			namespace,
			0,
			-1
		)

		vim.api.nvim_buf_set_lines(
			buf,
			0,
			-1,
			false,
			self.lines
		)

		for _, mark in ipairs(self.marks) do
			vim.api.nvim_buf_set_extmark(
				buf,
				namespace,
				mark.row,
				mark.first,
				{
					end_col = mark.last,

					hl_group = mark.hl_group
						or theme.group(mark.color),

					priority = mark.priority or 100,
				}
			)
		end
	end, debug.traceback)

	vim.bo[buf].modifiable = false

	if not ok then
		error(err)
	end
end

return M
