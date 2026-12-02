local M = {}

local document = require("core.ui_v2.document")

M.fit = document.fit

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

    local formatted = tostring(value)
        :reverse()
        :gsub("(%d%d%d)", "%1,")
        :reverse()
        :gsub("^,", "")
        :gsub("^%-%,", "-")

    return formatted
end

function M.occurrence_lines(occurrence)
    local first = occurrence.row
    local last = occurrence.end_row

    if occurrence.end_col == 0
        and last > first then
        last = last - 1
    end

    return first + 1, last + 1
end

function M.occurrence_path(occurrence)
    return occurrence.relative_path
        or occurrence.path
        or "Unknown"
end

function M.location(occurrence)
    local first, last =
        M.occurrence_lines(occurrence)

    local path = M.occurrence_path(occurrence)

    if first == last then
        return string.format(
            "%s:%d",
            path,
            first
        )
    end

    return string.format(
        "%s:%d-%d",
        path,
        first,
        last
    )
end

return M
