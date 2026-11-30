local M = {}

local theme = require("core.ui.theme")

local namespace = vim.api.nvim_create_namespace(
	"GoVimUI_Settings"
)

local function width(text)
	return vim.fn.strdisplaywidth(text)
end

local function fit(text, maximum)
	text = tostring(text)

	if maximum <= 0 then
		return ""
	end

	if width(text) <= maximum then
		return text
	end

	while width(text) >= maximum do
		text = vim.fn.strcharpart(
			text,
			0,
			vim.fn.strchars(text) - 1
		)
	end

	return text .. "…"
end

local function pad(text, maximum)
	text = fit(text, maximum)

	return text .. string.rep(
		" ",
		math.max(0, maximum - width(text))
	)
end

local function wrap(text, maximum)
	maximum = math.max(1, maximum)

	local lines = {}
	local current = ""

	for word in tostring(text):gmatch("%S+") do
		local candidate = current == ""
			and word
			or current .. " " .. word

		if width(candidate) > maximum then
			if current ~= "" then
				table.insert(lines, current)
			end

			current = word
		else
			current = candidate
		end

		while width(current) > maximum do
			local count = vim.fn.strchars(current)
			local length = 1

			while length < count
				and width(vim.fn.strcharpart(
					current, 0, length + 1
				)) <= maximum do
				length = length + 1
			end

			table.insert(
				lines,
				vim.fn.strcharpart(current, 0, length)
			)

			current = vim.fn.strcharpart(
				current,
				length
			)
		end
	end

	if current ~= "" then
		table.insert(lines, current)
	end

	return lines
end

local function format_value(item, value)
	if item.format then
		return tostring(item.format(value))
	end

	if value == nil then
		return "None"
	end

	if type(value) == "boolean" then
		return value and "ON" or "OFF"
	end

	if type(value) == "table" then
		if vim.tbl_isempty(value) then
			return "None"
		end

		return vim.json.encode(value)
	end

	if value == "" then
		return "None"
	end

	return tostring(value)
end

local function value_color(value, modified)
	if modified then
		return "modified"
	end

	if type(value) == "boolean" then
		return value and "enabled" or "disabled"
	end

	return "cyan"
end

-- Document

local function document(window)
	return {
		width = window:size().width,
		lines = {},
		marks = {},
		rows = {},
	}
end

local function highlight(
	doc,
	row,
	first,
	last,
	color,
	priority
)
	if last <= first then
		return
	end

	table.insert(doc.marks, {
		row = row,
		first = first,
		last = last,
		color = color,
		priority = priority or 20,
	})
end

local function add(doc, text, color)
	text = tostring(text or "")

	table.insert(doc.lines, text)

	local row = #doc.lines - 1

	if color then
		highlight(
			doc,
			row,
			0,
			#text,
			color
		)
	end

	return row
end

local function separator(doc)
	add(
		doc,
		string.rep("─", doc.width),
		"separator"
	)
end

local function select_row(doc, row)
	local text = doc.lines[row + 1]

	highlight(
		doc,
		row,
		0,
		#text,
		"selection",
		10
	)
end

local function apply(window, doc)
	if not window:valid() then
		return
	end

	window:set_lines(doc.lines)

	vim.api.nvim_buf_clear_namespace(
		window.buf,
		namespace,
		0,
		-1
	)

	for _, mark in ipairs(doc.marks) do
		vim.api.nvim_buf_set_extmark(
			window.buf,
			namespace,
			mark.row,
			mark.first,
			{
				end_col = mark.last,

				hl_group = theme.group(
					mark.color
				),

				hl_mode = "combine",

				priority = mark.priority,
			}
		)
	end
end

local function set_cursor(window, row)
	if not window:valid() or not row then
		return
	end

	vim.api.nvim_win_set_cursor(
		window.win,
		{ row + 1, 0 }
	)
end

-- Header

function M.render_header(window, state)
	if not window:valid() then
		return
	end

	local doc = document(window)

	add(
		doc,
		fit(
			"  " .. state.title,
			doc.width
		),
		"title"
	)

	add(
		doc,
		fit(
			"  Global configuration"
			.. " · Changes saved automatically",
			doc.width
		),
		"description"
	)

	separator(doc)

	apply(window, doc)
end

-- Categories

function M.render_categories(window, state)
	if not window:valid() then
		return
	end

	local doc = document(window)

	add(doc, "")
	add(doc, fit("  CATEGORIES", doc.width), "muted")
	add(doc, "")

	for index, category in ipairs(state.categories) do
		local active = index == state.category

		local marker = active
			and "  › "
			or "    "

		local text = pad(
			marker .. category.label,
			doc.width
		)

		local row = add(
			doc,
			text,
			active and "title" or "text"
		)

		doc.rows[index] = row

		if active then
			select_row(doc, row)
		end

		add(doc, "")
	end

	apply(window, doc)

	state.category_rows = doc.rows

	set_cursor(
		window,
		doc.rows[state.category]
	)
end

-- Settings

local function render_setting(
	doc,
	state,
	category,
	item,
	index
)
	local value = state.values[
	category.id
	][item.key]

	local default = state.defaults[
	category.id
	][item.key]

	local modified = not vim.deep_equal(
		value,
		default
	)

	local selected =
		state.focus == "settings"
		and state.option == index

	local first_row = #doc.lines

	local marker = selected
		and "  › "
		or "    "

	local label = marker .. item.label

	local formatted = format_value(
		item,
		value
	)

	if modified then
		formatted = formatted .. " *"
	end

	local value_width = math.min(
		width(formatted),
		math.max(
			1,
			math.floor(doc.width * 0.35)
		)
	)

	formatted = fit(
		formatted,
		value_width
	)

	local label_width = math.max(
		0,
		doc.width - value_width - 4
	)

	label = pad(
		label,
		label_width
	)

	local text = label
		.. "  "
		.. formatted
		.. "  "

	local row = add(
		doc,
		pad(text, doc.width)
	)

	doc.rows[index] = row

	highlight(
		doc,
		row,
		0,
		#label,
		selected and "title" or "heading"
	)

	local value_start = #label + 2

	highlight(
		doc,
		row,
		value_start,
		value_start + #formatted,
		value_color(value, modified)
	)

	if item.description
		and item.description ~= "" then
		local description_lines = wrap(
			item.description,
			doc.width - 6
		)

		for _, line in ipairs(description_lines) do
			add(
				doc,
				pad("    " .. line, doc.width),
				"description"
			)
		end
	end

	if modified then
		local default_text = "Default: "
			.. format_value(item, default)

		for _, line in ipairs(wrap(
			default_text,
			doc.width - 6
		)) do
			add(
				doc,
				pad("    " .. line, doc.width),
				"muted"
			)
		end
	end

	local last_row = #doc.lines - 1

	if selected then
		for selected_row = first_row, last_row do
			select_row(doc, selected_row)
		end
	end

	add(doc, "")
end

function M.render_category_header(window, state)
    if not window:valid() then
        return
    end

    local category = state.categories[
        state.category
    ]

    local doc = document(window)

    add(doc, "")

    add(
        doc,
        fit("  " .. category.label, doc.width),
        "title"
    )

    add(
        doc,
        fit(
            "  " .. (category.description or ""),
            doc.width
        ),
        "description"
    )

    add(doc, "")
    separator(doc)

    apply(window, doc)
end

function M.render_settings(window, state)
    if not window:valid() then
        return
    end

    local category = state.categories[
        state.category
    ]

    local doc = document(window)

    add(doc, "")

    for index, item in ipairs(category.options) do
        render_setting(
            doc,
            state,
            category,
            item,
            index
        )
    end

    apply(window, doc)

    state.setting_rows = doc.rows

    set_cursor(
        window,
        doc.rows[state.option]
    )
end

-- Footer

function M.render_footer(window, state)
	if not window:valid() then
		return
	end

	local doc = document(window)

	separator(doc)

	local focus = state.focus == "categories"
		and "Categories"
		or "Settings"

	add(
		doc,
		fit(
			"  Focus: " .. focus,
			doc.width
		),
		"title"
	)

	add(
		doc,
		fit(
			"  Tab Switch · Enter Edit · j/k Move"
			.. " · r Reset · R Reset category"
			.. " · X Reset all · q Close",
			doc.width
		),
		"footer"
	)

	apply(window, doc)
end

function M.render(windows, state)
    M.render_header(
        windows.header,
        state
    )

    M.render_categories(
        windows.categories,
        state
    )

    M.render_category_header(
        windows.category_header,
        state
    )

    M.render_settings(
        windows.settings,
        state
    )

    M.render_footer(
        windows.footer,
        state
    )
end

return M
