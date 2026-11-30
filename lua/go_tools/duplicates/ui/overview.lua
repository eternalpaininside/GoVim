local M = {}

local provider = require("go_tools.duplicates.ui.provider")

local function percent(value)
    if value == nil then
        return "N/A"
    end

    return string.format("%.2f%%", value)
end

local function density_color(value)
    if value >= 20 then
        return "red"
    elseif value >= 10 then
        return "yellow"
    end

    return "green"
end

local function metric(label, value, color)
    return {
        type = "segments",
        items = {
            {
                text = "  " .. label .. ": ",
                color = "muted",
            },
            {
                text = tostring(value or "N/A"),
                color = color or "text",
            },
        },
    }
end

local function affected_table(id, title, rows, packages, callback)
    return {
        type = "table",
        id = id,
        title = title,
        rows = rows,

        show_status = false,

        columns = {
            {
                key = "name",
                label = packages and "PACKAGE" or "FILE",
                flex = 1,

                value = function(item)
                    return packages
                        and item.name
                        or item.relative_path or item.path
                end,
            },
            {
                key = packages and "files" or "total_lines",
                label = packages and "FILES" or "LINES",
                width = 10,
                align = "right",
            },
            {
                key = "duplicated_lines",
                label = "DUPLICATED",
                width = 12,
                align = "right",
                color = "yellow",
            },
            {
                key = "density",
                label = "DENSITY",
                width = 12,
                align = "right",
                format = percent,
                color = density_color,
            },
        },

        row_id = function(item)
            return packages and item.name or item.path
        end,

        on_select = callback,
    }
end

function M.components(context, callbacks)
    local data = context.data

    if not data then
        return {
            {
                type = "text",
                text = "  No analysis results",
                color = "muted",
            },
        }
    end

    callbacks = callbacks or {}

    local stats = data.statistics

    local components = {
        {
            type = "heading",
            text = "PROJECT OVERVIEW",
        },

        metric("Project", vim.fs.basename(data.root), "blue"),

        metric(
            "Analyzed",
            data.timestamp
                and os.date("%d.%m.%Y %H:%M:%S", data.timestamp)
        ),

        {
            type = "space",
        },
        {
            type = "cards",
            columns = 3,
            large = true,

            items = {
                {
                    label = "Duplication",
                    value = percent(stats.density),
                    color = density_color(stats.density),
                },
                {
                    label = "Groups",
                    value = stats.group_count,
                    color = "blue",
                },
                {
                    label = "Occurrences",
                    value = stats.occurrence_count,
                    color = "purple",
                },
                {
                    label = "Duplicated lines",
                    value = stats.duplicated_lines,
                    color = "cyan",
                },
                {
                    label = "Affected files",
                    value = stats.affected_files,
                    color = "yellow",
                },
                {
                    label = "Similarity",
                    value = percent(stats.average_similarity * 100),
                    color = "cyan",
                },
            },
        },
        {
            type = "space",
        },
        {
            type = "heading",
            text = "DUPLICATION DENSITY",
        },
        {
            type = "progress",
            label = "Line density",
            value = stats.density,
            maximum = 100,
            color = density_color(stats.density),
        },
        {
            type = "progress",
            label = "Token density",
            value = stats.token_density,
            maximum = 100,
            color = density_color(stats.token_density),
        },

        metric("Total lines", stats.total_lines),
        metric("Duplicated lines", stats.duplicated_lines, "yellow"),
        metric("Total tokens", stats.total_tokens),
        metric("Duplicated tokens", stats.duplicated_tokens, "yellow"),

        {
            type = "space",
        },
        {
            type = "heading",
            text = "DUPLICATE DISTRIBUTION",
        },
        {
            type = "distribution",

            items = {
                {
                    label = "Exact",
                    value = stats.kinds.exact or 0,
                    color = "red",
                },
                {
                    label = "Structural",
                    value = stats.kinds.structural or 0,
                    color = "yellow",
                },
                {
                    label = "Similar",
                    value = stats.kinds.similar or 0,
                    color = "blue",
                },
            },
        },

        metric("Duplicate pairs", stats.pair_count),

        metric(
            "Average similarity",
            percent(stats.average_similarity * 100),
            "cyan"
        ),

        {
            type = "space",
        },
        {
            type = "heading",
            text = "LARGEST DUPLICATE GROUP",
        },
    }

    local function add(component)
        components[#components + 1] = component
    end

    local group = data.largest_group

    if group then
        add(metric("Type", group.kind))
        add(metric("Occurrences", group.occurrence_count, "purple"))
        add(metric("Pairs", group.pair_count))

        add(metric(
            "Minimum similarity",
            percent(group.min_similarity * 100)
        ))

        add(metric(
            "Maximum similarity",
            percent(group.max_similarity * 100)
        ))

        add(metric(
            "Token range",
            string.format("%d - %d", group.min_tokens, group.max_tokens)
        ))

        add({
            type = "text",
            id = "largest-group",
            text = "  [ Open duplicate group ]",
            color = "blue",
            selectable = true,

            on_select = function()
                if callbacks.group then
                    callbacks.group(group, context)
                end
            end,
        })
    else
        add({
            type = "text",
            text = "  No duplicate groups",
            color = "muted",
        })
    end

    add({ type = "space" })

    add(affected_table(
        "affected-files",
        "MOST AFFECTED FILES",
        data.affected_files,
        false,
        function(item)
            if callbacks.file then
                callbacks.file(item, context)
            end
        end
    ))

    add({ type = "space" })

    add(affected_table(
        "affected-packages",
        "MOST AFFECTED PACKAGES",
        data.affected_packages,
        true,
        function(item)
            if callbacks.package then
                callbacks.package(item, context)
            end
        end
    ))

    add({ type = "space" })

    add({
        type = "heading",
        text = "ANALYSIS INFORMATION",
    })

    add(metric("Analyzed files", stats.total_files))
    add(metric("Affected files", stats.affected_files, "yellow"))
    add(metric("Skipped invalid files", stats.skipped_files))

    if data.cache.cached ~= nil then
        add(metric("Cached files", data.cache.cached, "green"))
        add(metric("Parsed files", data.cache.parsed, "cyan"))
        add(metric("Cache hit rate", percent(data.hit_rate), "green"))
    end

    if data.duration_ms ~= nil then
        add(metric(
            "Analysis time",
            string.format("%.2f ms", data.duration_ms),
            "cyan"
        ))
    end

    return components
end

function M.tab(result, callbacks)
    return {
        id = "overview",
        label = "Overview",

        data = provider.overview(result),

        footer = "j/k Move | Enter Open | gg Top | G Bottom | q Close",

        components = function(context)
            return M.components(context, callbacks)
        end,
    }
end

return M
