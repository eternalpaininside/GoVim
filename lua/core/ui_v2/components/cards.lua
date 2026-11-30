local document = require("core.ui_v2.document")
local big_number = require("core.ui_v2.components.big_number")

local M = {}

local function resolve(value, screen)
    if type(value) == "function" then
        return value(screen.state, screen)
    end

    return value
end

local function prepare_item(item, component, screen)
    local value = resolve(item.value, screen)

    if item.format then
        value = item.format(value, item)
    end

    local color = item.color

    if type(color) == "function" then
        color = color(value, item)
    end

    local large = resolve(item.large, screen)

    if large == nil then
        large = resolve(component.large, screen)
    end

    local prepared = {
        label = resolve(item.label, screen) or "",
        value = tostring(value or ""),
        color = color or "cyan",

        description =
            resolve(item.description, screen) or "",

        description_color =
            item.description_color or "muted",

        large = large == true,
    }

    if prepared.large then
        prepared.glyphs = big_number.render(
            prepared.value
        )
    end

    return prepared
end

local function append(segments, text, color)
    segments[#segments + 1] = {
        text = text,
        color = color,
    }
end

local function content(segments, text, color, size, align)
    append(segments, "│ ", "separator")

    append(
        segments,
        document.fit(text, size - 4, align),
        color
    )

    append(segments, " │", "separator")
end

local function new_line()
    return {
        { text = "  " },
    }
end

local function render_group(doc, items, first, last)
    local count = last - first + 1
    local gap = 2

    local available =
        doc.width - 4 - gap * (count - 1)

    local width = math.floor(available / count)
    local remainder = available % count

    local top = new_line()
    local labels = new_line()
    local descriptions = new_line()
    local bottom = new_line()

    local large_group = false
    local sizes = {}

    for index = first, last do
        local item = items[index]
        local size = width

        if index - first < remainder then
            size = size + 1
        end

        sizes[index] = size

        if item.glyphs
            and big_number.width(item.glyphs)
                <= size - 4 then

            large_group = true
        end
    end

    local value_height = large_group and 3 or 1
    local values = {}

    for row = 1, value_height do
        values[row] = new_line()
    end

    local all_lines = {
        top,
        labels,
    }

    for _, line in ipairs(values) do
        all_lines[#all_lines + 1] = line
    end

    all_lines[#all_lines + 1] = descriptions
    all_lines[#all_lines + 1] = bottom

    for index = first, last do
        local item = items[index]
        local size = sizes[index]

        append(
            top,
            "╭" .. string.rep("─", size - 2) .. "╮",
            "separator"
        )

        content(
            labels,
            item.label,
            "muted",
            size
        )

        local use_large =
            large_group
            and item.glyphs ~= nil
            and big_number.width(item.glyphs)
                <= size - 4

        for row = 1, value_height do
            local text = ""

            if use_large then
                text = item.glyphs[row]
            elseif row == math.ceil(value_height / 2) then
                text = item.value
            end

            content(
                values[row],
                text,
                item.color,
                size,
                large_group and "center" or nil
            )
        end

        content(
            descriptions,
            item.description,
            item.description_color,
            size
        )

        append(
            bottom,
            "╰" .. string.rep("─", size - 2) .. "╯",
            "separator"
        )

        if index < last then
            for _, segments in ipairs(all_lines) do
                append(
                    segments,
                    string.rep(" ", gap)
                )
            end
        end
    end

    for _, segments in ipairs(all_lines) do
        doc:segments(segments)
    end
end

function M.render(doc, component, screen)
    local source = resolve(
        component.items,
        screen
    ) or {}

    if #source == 0 then
        return
    end

    local items = {}

    for _, item in ipairs(source) do
        items[#items + 1] = prepare_item(
            item,
            component,
            screen
        )
    end

    if component.title then
        doc:heading(component.title)
    end

    local min_width = math.max(
        12,
        component.min_width or 22
    )

    local max_columns = math.max(
        1,
        math.floor(component.columns or 4)
    )

    local columns = math.max(
        1,
        math.min(
            max_columns,
            math.floor(
                (doc.width - 2) / (min_width + 2)
            )
        )
    )

    if doc.width < 12 then
        for _, item in ipairs(items) do
            doc:add(
                document.fit(
                    item.label,
                    doc.width
                ),
                { color = "muted" }
            )

            doc:add(
                document.fit(
                    item.value,
                    doc.width
                ),
                { color = item.color }
            )
        end

        return
    end

    for first = 1, #items, columns do
        if first > 1 then
            doc:space()
        end

        render_group(
            doc,
            items,
            first,
            math.min(
                #items,
                first + columns - 1
            )
        )
    end
end

return M
