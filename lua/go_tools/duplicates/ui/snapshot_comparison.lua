local M = {}

local ui = require("core.ui_v2")
local history = require("go_tools.duplicates.storage.history")

local metrics = {
    { label = "Analyzed files", key = "total_files" },
    { label = "Affected files", key = "affected_files", tracked = true },
    { label = "Skipped files", key = "skipped_files" },

    { label = "Total lines", key = "total_lines" },
    { label = "Duplicated lines", key = "duplicated_lines", tracked = true },

    { label = "Total tokens", key = "total_tokens" },
    { label = "Duplicated tokens", key = "duplicated_tokens", tracked = true },

    { label = "Duplicate groups", key = "group_count", tracked = true },
    { label = "Occurrences", key = "occurrence_count", tracked = true },
    { label = "Pairs", key = "pair_count", tracked = true },

    {
        label = "Line density",
        key = "density",
        percent = true,
        tracked = true,
    },
    {
        label = "Token density",
        key = "token_density",
        percent = true,
        tracked = true,
    },
}

local function percent(value)
    return string.format("%.2f%%", value or 0)
end

local function density_color(value)
    if value >= 20 then
        return "red"
    elseif value >= 10 then
        return "yellow"
    end

    return "green"
end

local function delta_color(value)
    if math.abs(value) < 0.000001 then
        return "muted"
    end

    return value < 0 and "green" or "red"
end

local function format_value(value, is_percent)
    if is_percent then
        return percent(value)
    end

    return tostring(value)
end

local function format_delta(value, is_percent)
    if is_percent then
        return string.format("%+.2f pp", value)
    end

    return string.format("%+d", value)
end

local function build_row(metric, a, b)
    return {
        id = metric.key,
        label = metric.label,

        baseline = a,
        target = b,
        delta = b - a,

        percent = metric.percent,
        tracked = metric.tracked,
    }
end

local function build_metrics(left, right)
    local rows = {}

    for _, metric in ipairs(metrics) do
        rows[#rows + 1] = build_row(
            metric,
            left.data[metric.key] or 0,
            right.data[metric.key] or 0
        )
    end

    return rows
end

local function build_kinds(left, right)
    local rows = {}

    local a = left.data.kinds or {}
    local b = right.data.kinds or {}

    for _, kind in ipairs({
        "exact",
        "structural",
        "similar",
    }) do
        rows[#rows + 1] = build_row({
            key = kind,

            label = kind:sub(1, 1):upper()
                .. kind:sub(2),

            tracked = true,
        }, a[kind] or 0, b[kind] or 0)
    end

    return rows
end

local function columns()
    return {
        {
            key = "label",
            label = "METRIC",
            flex = 1,
        },
        {
            key = "baseline",
            label = "BASELINE",
            width = 16,
            align = "right",

            format = function(value, row)
                return format_value(
                    value,
                    row.percent
                )
            end,
        },
        {
            key = "target",
            label = "TARGET",
            width = 16,
            align = "right",

            format = function(value, row)
                return format_value(
                    value,
                    row.percent
                )
            end,
        },
        {
            key = "delta",
            label = "CHANGE",
            width = 16,
            align = "right",

            format = function(value, row)
                return format_delta(
                    value,
                    row.percent
                )
            end,

            color = function(value, row)
                if not row.tracked then
                    return "text"
                end

                return delta_color(value)
            end,
        },
    }
end

local function snapshot_info(snapshot)
    local git = snapshot.git or {}

    return table.concat({
        snapshot.name or snapshot.id,

        os.date(
            "%d.%m.%Y %H:%M",
            snapshot.timestamp
        ),

        git.branch or "Unknown branch",
    }, " | ")
end

local function components(left, right)
    local baseline = left.data.density or 0
    local target = right.data.density or 0
    local change = target - baseline

    local result = {
        {
            type = "heading",
            text = "SNAPSHOT COMPARISON",
        },
        {
            type = "segments",

            items = {
                {
                    text = "  Baseline: ",
                    color = "muted",
                },
                {
                    text = snapshot_info(left),
                    color = "blue",
                },
            },
        },
        {
            type = "segments",

            items = {
                {
                    text = "  Target:   ",
                    color = "muted",
                },
                {
                    text = snapshot_info(right),
                    color = "cyan",
                },
            },
        },
    }

    if not vim.deep_equal(
        left.settings,
        right.settings
    ) then
        vim.list_extend(result, {
            { type = "space" },
            {
                type = "text",

                text = "  Warning: analysis settings differ",

                color = "yellow",
            },
        })
    end

    vim.list_extend(result, {
        { type = "space" },

        {
            type = "cards",
            columns = 3,
            large = true,

            items = {
                {
                    label = "Baseline density",
                    value = percent(baseline),
                    color = density_color(baseline),
                },
                {
                    label = "Target density",
                    value = percent(target),
                    color = density_color(target),
                },
                {
                    label = "Density change",

                    value = string.format(
                        "%+.2f",
                        change
                    ),

                    description = "Percentage points",
                    color = delta_color(change),
                },
            },
        },

        { type = "space" },

        {
            type = "heading",
            text = "METRICS",
        },
        {
            type = "table",
            id = "comparison_metrics",

            rows = build_metrics(left, right),
            columns = columns(),
        },

        { type = "space" },

        {
            type = "heading",
            text = "DUPLICATE TYPES",
        },
        {
            type = "table",
            id = "comparison_kinds",

            rows = build_kinds(left, right),
            columns = columns(),
        },
    })

    return result
end

function M.open(left, right)
    return ui.open({
        title = "Snapshot Comparison",
        filetype = "go-duplicates-comparison",

        width = 0.90,
        height = 0.90,

        footer = "s Swap | j/k Move | q Back",

        components = function()
            return components(left, right)
        end,

        actions = {
            s = function(screen)
                left, right = right, left
                screen:render()
            end,
        },
    })
end

function M.select(root, entry, entries, done)
    local candidates = {}

    for _, other in ipairs(entries or {}) do
        if other.id ~= entry.id then
            candidates[#candidates + 1] = other
        end
    end

    if #candidates == 0 then
        done(
            false,
            "At least two snapshots are required"
        )

        return
    end

    vim.ui.select(candidates, {
        prompt = "Select target snapshot",

        format_item = function(item)
            return string.format(
                "%s | %s | %s",

                item.name or item.id,

                os.date(
                    "%d.%m.%Y %H:%M",
                    item.timestamp
                ),

                percent(item.density)
            )
        end,
    }, function(choice)
        if not choice then
            done(false)
            return
        end

        local left, left_error = history.load(
            root,
            entry.id
        )

        local right, right_error = history.load(
            root,
            choice.id
        )

        if not left or not right then
            done(
                false,
                left_error
                    or right_error
                    or "Cannot load snapshots"
            )

            return
        end

        local ok, err = pcall(
            M.open,
            left,
            right
        )

        if not ok then
            done(false, err)
            return
        end

        done(true)
    end)
end

return M
