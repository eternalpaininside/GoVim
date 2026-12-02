local M = {}

local ui = require("core.ui_v2")

local history = require(
    "go_tools.duplicates.storage.history"
)

local function percent(value)
    if value == nil then
        return "N/A"
    end

    return string.format("%.2f%%", value)
end

local function density_color(value)
    if value == nil then
        return "muted"
    elseif value >= 20 then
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

function M.components(snapshot)
    local data = snapshot.data
    local git = snapshot.git or {}
    local kinds = data.kinds or {}

    local similarity = data.average_similarity
        and data.average_similarity * 100

    return {
        {
            type = "heading",
            text = "SNAPSHOT OVERVIEW",
        },

        metric("Name", snapshot.name, "blue"),

        metric(
            "Saved at",
            os.date(
                "%d.%m.%Y %H:%M:%S",
                snapshot.timestamp
            )
        ),

        metric("Branch", git.branch, "purple"),

        metric(
            "Commit",
            git.commit and git.commit:sub(1, 12),
            "cyan"
        ),

        { type = "space" },

        {
            type = "cards",
            columns = 3,
            large = true,

            items = {
                {
                    label = "Duplication",
                    value = percent(data.density),
                    color = density_color(data.density),
                },
                {
                    label = "Groups",
                    value = data.group_count,
                    color = "blue",
                },
                {
                    label = "Occurrences",
                    value = data.occurrence_count,
                    color = "purple",
                },
                {
                    label = "Duplicated lines",
                    value = data.duplicated_lines,
                    color = "cyan",
                },
                {
                    label = "Affected files",
                    value = data.affected_files,
                    color = "yellow",
                },
                {
                    label = "Similarity",
                    value = percent(similarity),
                    color = "cyan",
                },
            },
        },

        { type = "space" },

        {
            type = "heading",
            text = "DUPLICATION DENSITY",
        },
        {
            type = "progress",
            label = "Line density",
            value = data.density or 0,
            maximum = 100,
            color = density_color(data.density),
        },
        {
            type = "progress",
            label = "Token density",
            value = data.token_density or 0,
            maximum = 100,
            color = density_color(data.token_density),
        },

        metric("Total lines", data.total_lines),

        metric(
            "Duplicated lines",
            data.duplicated_lines,
            "yellow"
        ),

        metric("Total tokens", data.total_tokens),

        metric(
            "Duplicated tokens",
            data.duplicated_tokens,
            "yellow"
        ),

        { type = "space" },

        {
            type = "heading",
            text = "DUPLICATE DISTRIBUTION",
        },
        {
            type = "distribution",

            items = {
                {
                    label = "Exact",
                    value = kinds.exact or 0,
                    color = "red",
                },
                {
                    label = "Structural",
                    value = kinds.structural or 0,
                    color = "yellow",
                },
                {
                    label = "Similar",
                    value = kinds.similar or 0,
                    color = "blue",
                },
            },
        },

        metric("Duplicate pairs", data.pair_count),

        metric(
            "Average similarity",
            percent(similarity),
            "cyan"
        ),

        { type = "space" },

        {
            type = "heading",
            text = "ANALYSIS INFORMATION",
        },

        metric("Analyzed files", data.total_files),

        metric(
            "Affected files",
            data.affected_files,
            "yellow"
        ),

        metric("Skipped files", data.skipped_files),
    }
end

function M.open(root, entry)
    if not entry then
        return
    end

    local snapshot, err = history.load(
        root,
        entry.id
    )

    if not snapshot then
        vim.notify(
            tostring(err or "Cannot load snapshot"),
            vim.log.levels.ERROR
        )

        return
    end

    return ui.open({
        title = "Duplicate Snapshot",
        filetype = "go-duplicates-snapshot",

        width = 0.85,
        height = 0.85,

        footer = "j/k Move | gg Top | G Bottom | q Back",

        components = M.components(snapshot),
    })
end

return M
