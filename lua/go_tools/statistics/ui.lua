local M = {}

M.colors = {
	text = "#c0caf5",
	muted = "#565f89",
	blue = "#7aa2f7",
	cyan = "#7dcfff",
	green = "#9ece6a",
	yellow = "#e0af68",
	purple = "#bb9af7",
	red = "#f7768e",
	border = "#414868",
	background = "#1a1b26",
	selected = "#292e42",
}

M.namespace = vim.api.nvim_create_namespace(
	"project_statistics_ui"
)

function M.setup()
	for name, color in pairs(M.colors) do
		vim.api.nvim_set_hl(
			0,
			"ProjectStats_" .. name,
			{ fg = color }
		)
	end

	vim.api.nvim_set_hl(0, "ProjectStats_active", {
		fg = M.colors.cyan,
		bold = true,
		bg = M.colors.selected,
	})

	vim.api.nvim_set_hl(0, "ProjectStats_title", {
		fg = M.colors.blue,
		bold = true,
	})
end

function M.width(value)
	return vim.fn.strdisplaywidth(tostring(value))
end

function M.fit(value, width, right)
	value = tostring(value or "")
	width = math.max(0, width)

	if width == 0 then
		return ""
	end

	if M.width(value) > width then
		while M.width(value) > width - 1 do
			value = vim.fn.strcharpart(
				value,
				0,
				vim.fn.strchars(value) - 1
			)
		end

		value = value .. "…"
	end

	local padding = string.rep(
		" ",
		math.max(0, width - M.width(value))
	)

	return right
		and padding .. value
		or value .. padding
end

function M.number(value)
	if value == nil then
		return "N/A"
	end

	if type(value) ~= "number" then
		return tostring(value)
	end

	if value % 1 ~= 0 then
		return string.format("%.2f", value)
	end

	local text = tostring(value)

	local formatted = text
		:reverse()
		:gsub("(%d%d%d)", "%1,")
		:reverse()
		:gsub("^,", "")
		:gsub("^%-%,", "-")

	return formatted
end

function M.delta(value)
	return (value > 0 and "+" or "")
		.. M.number(value)
end

function M.bar(value, maximum, width)
	local ratio = maximum > 0
		and value / maximum
		or 0

	ratio = math.max(0, math.min(1, ratio))

	local filled = math.floor(ratio * width + 0.5)

	return string.rep("█", filled)
		.. string.rep("░", width - filled)
end

function M.new(width)
	return {
		width = width,
		lines = {},
		marks = {},
		actions = {},
		ids = {},
	}
end

function M.add(document, text, color, action, id)
	table.insert(document.lines, text)

	local row = #document.lines

	if color then
		table.insert(document.marks, {
			row = row - 1,
			start_col = 0,
			end_col = #text,
			group = "ProjectStats_" .. color,
		})
	end

	if action then
		document.actions[row] = action
	end

	if id then
		document.ids[row] = id
	end

	return row
end

function M.segments(document, segments, action, id)
	local text = ""
	local marks = {}

	for _, segment in ipairs(segments) do
		local value = tostring(segment[1] or "")
		local first = #text

		text = text .. value

		if segment[2] and #value > 0 then
			table.insert(marks, {
				start_col = first,
				end_col = #text,
				group = "ProjectStats_" .. segment[2],
			})
		end
	end

	local row = M.add(document, text, nil, action, id)

	for _, mark in ipairs(marks) do
		mark.row = row - 1
		table.insert(document.marks, mark)
	end
end

function M.separator(document)
	M.add(
		document,
		string.rep("─", document.width),
		"border"
	)
end

function M.heading(document, title)
	M.add(document, "")
	M.add(document, "  " .. title, "title")
	M.separator(document)
end

function M.cards(document, cards)
	local columns = document.width >= 90 and 3
		or document.width >= 54 and 2
		or 1

	local gap = 2

	local width = math.floor(
		(document.width - gap * (columns - 1))
		/ columns
	)

	local inner = width - 4

	for first = 1, #cards, columns do
		local top = {}
		local labels = {}
		local values = {}
		local bottom = {}

		for index = first, math.min(
			#cards, first + columns - 1
		) do
			local card = cards[index]

			if index > first then
				for _, segments in ipairs({
					top, labels, values, bottom,
				}) do
					table.insert(segments, {
						string.rep(" ", gap),
					})
				end
			end

			table.insert(top, {
				"┌" .. string.rep("─", width - 2) .. "┐",
				"border",
			})

			table.insert(labels, { "│ ", "border" })
			table.insert(labels, {
				M.fit(card[1], inner),
				"muted",
			})
			table.insert(labels, { " │", "border" })

			table.insert(values, { "│ ", "border" })
			table.insert(values, {
				M.fit(M.number(card[2]), inner),
				card[3] or "cyan",
			})
			table.insert(values, { " │", "border" })

			table.insert(bottom, {
				"└" .. string.rep("─", width - 2) .. "┘",
				"border",
			})
		end

		M.segments(document, top)
		M.segments(document, labels)
		M.segments(document, values)
		M.segments(document, bottom)
	end
end

function M.table_row(document, columns, values, action, id)
	local segments = {}

	for index, column in ipairs(columns) do
		if index > 1 then
			table.insert(segments, { "  " })
		end

		table.insert(segments, {
			M.fit(
				values[index],
				column.width,
				column.right
			),
			column.color or "text",
		})
	end

	M.segments(document, segments, action, id)
end

function M.table_header(document, columns)
	local header = {}
	local values = {}

	for _, column in ipairs(columns) do
		table.insert(header, {
			width = column.width,
			right = column.right,
			color = "blue",
		})

		table.insert(values, column.name)
	end

	M.table_row(document, header, values)
	M.separator(document)
end

function M.chart(document, points, height)
	if #points == 0 then
		M.add(document, "  No history available", "muted")
		return
	end

	height = height or 8

	local width = math.max(
		10,
		math.min(100, document.width - 14)
	)

	local maximum = 1

	for _, point in ipairs(points) do
		maximum = math.max(maximum, point.value)
	end

	local step = math.max(
		1,
		math.ceil(maximum / (height - 1))
	)

	maximum = step * (height - 1)

	local cells = {}

	for row = 1, height do
		cells[row] = {}

		for col = 1, width do
			cells[row][col] = " "
		end
	end

	local function put(x, y, char)
		if cells[y] and cells[y][x] then
			cells[y][x] = char
		end
	end

	local function connect(x1, y1, x2, y2)
		local dx = math.abs(x2 - x1)
		local dy = math.abs(y2 - y1)

		local sx = x1 < x2 and 1 or -1
		local sy = y1 < y2 and 1 or -1

		local err = dx - dy

		while true do
			put(x1, y1, "•")

			if x1 == x2 and y1 == y2 then
				break
			end

			local e2 = 2 * err

			if e2 > -dy then
				err = err - dy
				x1 = x1 + sx
			end

			if e2 < dx then
				err = err + dx
				y1 = y1 + sy
			end
		end
	end

	local previous
	local coordinates = {}

	for index, point in ipairs(points) do
		local x = #points == 1
			and math.floor(width / 2)
			or math.floor(
				(index - 1) / (#points - 1)
				* (width - 1)
			) + 1

		local y = height - math.floor(
			point.value / maximum
			* (height - 1) + 0.5
		)

		if previous then
			connect(previous.x, previous.y, x, y)
		end

		previous = { x = x, y = y }
		table.insert(coordinates, previous)
	end

	for _, point in ipairs(coordinates) do
		put(point.x, point.y, "●")
	end

	for row = 1, height do
		local value = (height - row) * step

		M.segments(document, {
			{ M.fit(M.number(value), 10, true), "muted" },
			{ " │ ", "border" },
			{ table.concat(cells[row]), "cyan" },
		})
	end

	M.add(
		document,
		string.rep(" ", 11)
		.. "└"
		.. string.rep("─", width + 1),
		"border"
	)

	local first = points[1].label or ""
	local last = points[#points].label or ""

	if #points == 1 then
		M.add(document, "             " .. first, "muted")
	else
		M.add(
			document,
			"             "
			.. first
			.. string.rep(
				" ",
				math.max(
					1,
					width - M.width(first) - M.width(last)
				)
			)
			.. last,
			"muted"
		)
	end
end

function M.render(window, document, selected_id)
	if not vim.api.nvim_win_is_valid(window.win) then
		return
	end

	local cursor = vim.api.nvim_win_get_cursor(window.win)

	vim.bo[window.buf].modifiable = true

	vim.api.nvim_buf_set_lines(
		window.buf, 0, -1, false, document.lines
	)

	vim.api.nvim_buf_clear_namespace(
		window.buf, M.namespace, 0, -1
	)

	for _, mark in ipairs(document.marks) do
		vim.api.nvim_buf_set_extmark(
			window.buf,
			M.namespace,
			mark.row,
			mark.start_col,
			{
				end_col = mark.end_col,
				hl_group = mark.group,
			}
		)
	end

	vim.bo[window.buf].modifiable = false

	local target = math.min(cursor[1], #document.lines)

	if selected_id then
		for row, id in pairs(document.ids) do
			if id == selected_id then
				target = row
				break
			end
		end
	end

	vim.api.nvim_win_set_cursor(
		window.win,
		{ math.max(1, target), 0 }
	)
end

function M.footer(window, text)
	if not vim.api.nvim_win_is_valid(window.win) then
		return
	end

	local width = vim.api.nvim_win_get_width(window.win)

	vim.api.nvim_win_set_config(window.win, {
		footer = {
			{
				M.fit(" " .. text .. " ", width),
				"ProjectStats_muted",
			},
		},
		footer_pos = "center",
	})
end

function M.window(title, filetype)
	M.setup()

	return require("snacks").win({
		title = title,
		title_pos = "center",
		position = "float",
		width = 0.94,
		height = 0.9,
		border = "rounded",

		wo = {
			number = false,
			relativenumber = false,
			cursorline = true,
			signcolumn = "no",
			foldcolumn = "0",
			wrap = false,
			winbar = "",
		},

		bo = {
			buftype = "nofile",
			bufhidden = "wipe",
			swapfile = false,
			filetype = filetype,
		},
	})
end

function M.stacked_bar(document, items)
    local width = math.max(1, document.width - 4)
    local total = 0

    for _, item in ipairs(items) do
        total = total + math.max(0, item.value)
    end

    if total == 0 then
        M.add(document, "  No language data", "muted")
        return
    end

    local segments = { { "  " } }
    local accumulated = 0
    local previous = 0

    for _, item in ipairs(items) do
        accumulated = accumulated + math.max(0, item.value)

        local boundary = math.floor(
            accumulated / total * width + 0.5
        )

        local count = boundary - previous
        previous = boundary

        if count > 0 then
            table.insert(segments, {
                string.rep("█", count),
                item.color,
            })
        end
    end

    M.segments(document, segments)
end

function M.language_distribution(document, entries)
    local palette = {
        Go = "#7dcfff",
        SQL = "#e0af68",
        YAML = "#bb9af7",
        Lua = "#7aa2f7",
        Python = "#e0af68",
        JavaScript = "#e0af68",
        TypeScript = "#7aa2f7",
        JSON = "#9ece6a",
        Markdown = "#a9b1d6",
        ["Go Module"] = "#9ece6a",
        ["Go Checksums"] = "#bb9af7",
        Other = "#565f89",
    }

    local fallback = {
        "#f7768e",
        "#73daca",
        "#ff9e64",
        "#9d7cd8",
        "#a9b1d6",
    }

    local items = {}
    local total = 0

    for _, entry in ipairs(entries) do
        total = total + (entry.lines or 0)
    end

    for index, entry in ipairs(entries) do
        local group = "language_" .. index

        vim.api.nvim_set_hl(
            0,
            "ProjectStats_" .. group,
            {
                fg = palette[entry.name]
                    or fallback[
                        (index - 1) % #fallback + 1
                    ],
            }
        )

        table.insert(items, {
            name = entry.name,
            value = entry.lines or 0,
            color = group,
        })
    end

    table.sort(items, function(a, b)
        if a.value == b.value then
            return a.name < b.name
        end

        return a.value > b.value
    end)

    M.add(document, "")
    M.stacked_bar(document, items)
    M.add(document, "")

    local name_width = math.max(
        8,
        document.width - 29
    )

    for _, item in ipairs(items) do
        local percentage = total > 0
            and item.value / total * 100
            or 0

        M.segments(document, {
            { "  " },
            { "● ", item.color },
            { M.fit(item.name, name_width), "text" },
            {
                M.fit(
                    M.number(item.value) .. " LOC",
                    15,
                    true
                ),
                "muted",
            },
            {
                M.fit(
                    string.format("%.2f%%", percentage),
                    10,
                    true
                ),
                "text",
            },
        })
    end
end

local digit_patterns = {
    ["0"] = { "█▀█", "█ █", "█▄█" },
    ["1"] = { "▄█ ", " █ ", "▄█▄" },
    ["2"] = { "▀▀█", "█▀▀", "█▄▄" },
    ["3"] = { "▀▀█", " ▀█", "▄▄█" },
    ["4"] = { "█ █", "▀▀█", "  █" },
    ["5"] = { "█▀▀", "▀▀█", "▄▄█" },
    ["6"] = { "█▀▀", "█▀█", "█▄█" },
    ["7"] = { "▀▀█", "  █", "  █" },
    ["8"] = { "█▀█", "█▀█", "█▄█" },
    ["9"] = { "█▀█", "▀▀█", "▄▄█" },
    [","] = { " ", " ", "▘" },
    ["."] = { " ", " ", "▪" },
    ["-"] = { "   ", "▀▀▀", "   " },
    ["+"] = { " ▄ ", "▀█▀", " ▀ " },
}

function M.big_number(value)
    local text = M.number(value)
    local rows = { "", "", "" }

    for index = 1, #text do
        local char = text:sub(index, index)
        local pattern = digit_patterns[char]

        if not pattern then
            return { "", text, "" }
        end

        for row = 1, 3 do
            if index > 1 then
                rows[row] = rows[row] .. " "
            end

            rows[row] = rows[row] .. pattern[row]
        end
    end

    return rows
end

function M.center(value, width)
    local remaining = math.max(
        0,
        width - M.width(value)
    )

    local left = math.floor(remaining / 2)
    local right = remaining - left

    return string.rep(" ", left)
        .. value
        .. string.rep(" ", right)
end

function M.big_cards(document, cards)
    local columns = document.width >= 100 and 3
        or document.width >= 64 and 2
        or 1

    local gap = 2

    local width = math.floor(
        (document.width - gap * (columns - 1))
            / columns
    )

    local inner = width - 4

    for first = 1, #cards, columns do
        local rows = {}

        for index = 1, 8 do
            rows[index] = {}
        end

        for index = first, math.min(
            #cards, first + columns - 1
        ) do
            local card = cards[index]
            local digits = M.big_number(card[2])
            local color = card[3] or "cyan"

            if M.width(digits[1]) > inner
                or M.width(digits[2]) > inner
                or M.width(digits[3]) > inner then

                digits = {
                    "",
                    M.fit(M.number(card[2]), inner),
                    "",
                }
            end

            if index > first then
                for _, row in ipairs(rows) do
                    table.insert(row, {
                        string.rep(" ", gap),
                    })
                end
            end

            table.insert(rows[1], {
                "┌" .. string.rep("─", width - 2) .. "┐",
                "border",
            })

            local function content(row, value, group)
                table.insert(rows[row], {
                    "│ ",
                    "border",
                })

                table.insert(rows[row], {
                    M.fit(value, inner),
                    group,
                })

                table.insert(rows[row], {
                    " │",
                    "border",
                })
            end

            content(2, card[1], "title")
            content(3, "", "text")

            for row = 1, 3 do
                content(
                    row + 3,
                    M.center(digits[row], inner),
                    color
                )
            end

            content(7, "", "text")

            table.insert(rows[8], {
                "└" .. string.rep("─", width - 2) .. "┘",
                "border",
            })
        end

        for _, row in ipairs(rows) do
            M.segments(document, row)
        end
    end
end

function M.change_percent(before, after)
    if type(before) ~= "number"
        or type(after) ~= "number"
        or before == 0 then
        return nil
    end

    return (after - before) / math.abs(before) * 100
end

function M.signed_percent(value)
    if value == nil then
        return "N/A"
    end

    return string.format("%+.2f%%", value)
end

function M.change_color(value)
    if value > 0 then
        return "green"
    elseif value < 0 then
        return "red"
    end

    return "muted"
end

function M.paired_bar(document, label, before, after)
    before = before or 0
    after = after or 0

    local maximum = math.max(before, after, 1)
    local delta = after - before

    local width = math.max(
        1,
        math.min(72, document.width - 20)
    )

    M.segments(document, {
        { "  " },
        { label, "title" },
        { "   " },
        { M.number(before), "muted" },
        { " → ", "muted" },
        { M.number(after), "text" },
        { "   " },
        { M.delta(delta), M.change_color(delta) },
    })

    M.segments(document, {
        { "  Base    ", "muted" },
        {
            M.bar(before, maximum, width),
            "muted",
        },
    })

    M.segments(document, {
        { "  Target  ", "blue" },
        {
            M.bar(after, maximum, width),
            "blue",
        },
    })

    M.add(document, "")
end

function M.comparison_cards(document, cards)
    local columns = document.width >= 100 and 3
        or document.width >= 60 and 2
        or 1

    local gap = 2

    local width = math.floor(
        (document.width - gap * (columns - 1))
            / columns
    )

    local inner = width - 4

    for first = 1, #cards, columns do
        local rows = { {}, {}, {}, {}, {}, {} }

        for index = first, math.min(
            #cards, first + columns - 1
        ) do
            local card = cards[index]

            local before = card[2]
            local after = card[3]
            local delta = after - before

            local percentage = M.change_percent(
                before,
                after
            )

            if index > first then
                for _, row in ipairs(rows) do
                    table.insert(row, {
                        string.rep(" ", gap),
                    })
                end
            end

            local function content(row, value, color)
                table.insert(rows[row], {
                    "│ ",
                    "border",
                })

                table.insert(rows[row], {
                    M.fit(value, inner),
                    color,
                })

                table.insert(rows[row], {
                    " │",
                    "border",
                })
            end

            table.insert(rows[1], {
                "┌" .. string.rep("─", width - 2) .. "┐",
                "border",
            })

            content(2, card[1], "title")

            content(
                3,
                M.delta(delta),
                M.change_color(delta)
            )

            content(
                4,
                M.number(before)
                    .. " → "
                    .. M.number(after),
                "text"
            )

            content(
                5,
                M.signed_percent(percentage),
                M.change_color(delta)
            )

            table.insert(rows[6], {
                "└" .. string.rep("─", width - 2) .. "┘",
                "border",
            })
        end

        for _, row in ipairs(rows) do
            M.segments(document, row)
        end
    end
end

return M
