local M = {}

local ui = require("go_tools.statistics.ui")
local comparison = require("go_tools.statistics.comparison")

local tabs = {
    "Overview",
    "Packages",
    "Files",
    "Languages",
}

local metrics = {
    {
        key = "code",
        label = "Code lines",
        description = "Source lines excluding comments and blanks",
    },
    {
        key = "lines",
        label = "Total lines",
        description = "All physical lines",
    },
    {
        key = "comments",
        label = "Comment lines",
        description = "Lines containing comments",
    },
    {
        key = "blank",
        label = "Blank lines",
        description = "Empty and whitespace-only lines",
    },
    {
        key = "functions",
        label = "Functions",
        description = "Declared Go functions",
    },
    {
        key = "methods",
        label = "Methods",
        description = "Functions with receivers",
    },
    {
        key = "structs",
        label = "Structs",
        description = "Declared structure types",
    },
    {
        key = "interfaces",
        label = "Interfaces",
        description = "Declared interface types",
    },
    {
        key = "complexity",
        label = "Cyclomatic complexity",
        description = "Sum of function complexity values",
    },
    {
        key = "size",
        label = "Source size",
        description = "Source file size in bytes",
    },
}

local sorts = {
    {
        key = "name",
        label = "Name",
        description = "Alphabetical order",
    },
    {
        key = "before",
        label = "Base value",
        description = "Value in the base snapshot",
    },
    {
        key = "after",
        label = "Target value",
        description = "Value in the target snapshot",
    },
    {
        key = "delta",
        label = "Absolute change",
        description = "Target minus base",
    },
    {
        key = "absolute",
        label = "Magnitude of change",
        description = "Largest changes regardless of sign",
    },
    {
        key = "percent",
        label = "Relative change",
        description = "Percentage change from the base",
    },
}

local summary_metrics = {
    { "Code lines", "code" },
    { "Total lines", "lines" },
    { "Files", "files" },
    { "Packages", "packages" },
    { "Functions", "functions" },
    { "Methods", "methods" },
}

local structure_metrics = {
    { "Functions", "functions" },
    { "Methods", "methods" },
    { "Structs", "structs" },
    { "Interfaces", "interfaces" },
    { "Other types", "types" },
    { "Constants", "constants" },
    { "Variables", "variables" },
    { "Tests", "tests" },
    { "Benchmarks", "benchmarks" },
    { "Fuzz tests", "fuzz_tests" },
}

local quality_metrics = {
    { "Total complexity", "complexity" },
    { "Average complexity", "average_complexity" },
    { "Maximum complexity", "max_complexity" },
    { "Average function length", "average_function_length" },
    { "Maximum function length", "max_function_length" },
    { "Comment ratio (%)", "comment_ratio" },
    { "Test-to-code ratio (%)", "test_ratio" },
}

local function get_label(items, key)
    for _, item in ipairs(items) do
        if item.key == key then
            return item.label
        end
    end

    return key
end

local function get_name(snapshot)
    return snapshot.snapshot_name
        or snapshot.name
        or "Project snapshot"
end

local function get_date(snapshot)
    if not snapshot.timestamp then
        return "Unknown date"
    end

    return os.date(
        "%Y-%m-%d %H:%M:%S",
        snapshot.timestamp
    )
end

local function get_commit(snapshot)
    if not snapshot.git then
        return "No Git information"
    end

    local branch = snapshot.git.branch or "Unknown branch"
    local commit = snapshot.git.commit or "Unknown commit"

    return branch .. " · " .. commit:sub(1, 10)
end

local function valid_metric(metric)
    return type(metric) == "table"
        and type(metric.before) == "number"
        and type(metric.after) == "number"
end

local function delta(metric)
    return metric.after - metric.before
end

local function choose(title, items, current, callback)
    local window = ui.window(
        title,
        "project-statistics-picker"
    )

    local selected = 1

    for index, item in ipairs(items) do
        if item.key == current then
            selected = index
            break
        end
    end

    local function valid()
        return vim.api.nvim_win_is_valid(window.win)
    end

    local function render()
        if not valid() then
            return
        end

        local width = vim.api.nvim_win_get_width(window.win)
        local document = ui.new(width - 2)

        ui.heading(document, title)

        for index, item in ipairs(items) do
            local active = index == selected

            ui.segments(document, {
                {
                    active and "  ▸ " or "    ",
                    active and "cyan" or "muted",
                },
                {
                    item.label,
                    active and "active" or "title",
                },
                {
                    item.key == current
                        and "  ✓"
                        or "",
                    "green",
                },
            }, nil, "option:" .. index)

            ui.add(
                document,
                "      " .. item.description,
                "muted"
            )

            ui.add(document, "")
        end

        ui.render(
            window,
            document,
            "option:" .. selected
        )

        ui.footer(
            window,
            "j/k Navigate · Enter Select · q Cancel"
        )
    end

    local function map(key, action)
        vim.keymap.set("n", key, action, {
            buffer = window.buf,
            silent = true,
            nowait = true,
        })
    end

    local function move(direction)
        selected = math.max(
            1,
            math.min(#items, selected + direction)
        )

        render()
    end

    map("j", function()
        move(1)
    end)

    map("k", function()
        move(-1)
    end)

    map("<Down>", function()
        move(1)
    end)

    map("<Up>", function()
        move(-1)
    end)

    map("<CR>", function()
        local key = items[selected].key

        window:close()
        callback(key)
    end)

    map("q", function()
        window:close()
    end)

    map("<Esc>", function()
        window:close()
    end)

    render()
end

function M.open(before, after)
    local state = {
        tab = 1,
        metric = "code",
        sort = "delta",
        descending = true,
        changed_only = false,
        expanded = {},
        document = nil,
        data = comparison.build(before, after),
    }

    local source_window = vim.api.nvim_get_current_win()

    local window = ui.window(
        "Statistics Comparison",
        "project-statistics-comparison"
    )

    local function valid()
        return vim.api.nvim_win_is_valid(window.win)
    end

    local function selected_id()
        if not valid() or not state.document then
            return nil
        end

        local row = vim.api.nvim_win_get_cursor(
            window.win
        )[1]

        return state.document.ids[row]
    end

    local function selected_action()
        if not valid() or not state.document then
            return nil
        end

        local row = vim.api.nvim_win_get_cursor(
            window.win
        )[1]

        return state.document.actions[row]
    end

    local function jump(path)
        if not path or path == "" then
            return
        end

        local root = state.data.after.root
            or state.data.before.root

        if not root then
            return
        end

        local absolute = path:sub(1, 1) == "/"
            and path
            or vim.fs.joinpath(root, path)

        if vim.fn.filereadable(absolute) ~= 1 then
            vim.notify(
                "Source file is not available",
                vim.log.levels.WARN
            )

            return
        end

        window:close()

        if vim.api.nvim_win_is_valid(source_window) then
            vim.api.nvim_set_current_win(source_window)
        end

        vim.cmd.edit(vim.fn.fnameescape(absolute))
    end

    local function header(document)
        local segments = { { "  " } }

        for index, tab in ipairs(tabs) do
            table.insert(segments, {
                " " .. index .. " " .. tab .. " ",
                state.tab == index
                    and "active"
                    or "muted",
            })

            table.insert(segments, { "  " })
        end

        ui.segments(document, segments)
        ui.separator(document)

        local base = state.data.before
        local target = state.data.after

        local width = math.floor(
            (document.width - 2) / 2
        )

        local inner = width - 4

        local left = {
            "BASE SNAPSHOT",
            get_name(base),
            get_date(base),
            get_commit(base),
        }

        local right = {
            "TARGET SNAPSHOT",
            get_name(target),
            get_date(target),
            get_commit(target),
        }

        local border = "┌"
            .. string.rep("─", width - 2)
            .. "┐"

        ui.segments(document, {
            { border, "border" },
            { "  " },
            { border, "blue" },
        })

        for index = 1, #left do
            ui.segments(document, {
                { "│ ", "border" },
                {
                    ui.fit(left[index], inner),
                    index == 1 and "title"
                        or index == 2 and "text"
                        or "muted",
                },
                { " │", "border" },
                { "  " },
                { "│ ", "blue" },
                {
                    ui.fit(right[index], inner),
                    index == 1 and "cyan"
                        or index == 2 and "text"
                        or "muted",
                },
                { " │", "blue" },
            })
        end

        local bottom = "└"
            .. string.rep("─", width - 2)
            .. "┘"

        ui.segments(document, {
            { bottom, "border" },
            { "  " },
            { bottom, "blue" },
        })

        ui.segments(document, {
            { "  Comparing Base → Target", "muted" },
            { "    [s] Swap snapshots", "blue" },
        })

        ui.separator(document)
    end

    local function summary(document)
        local cards = {}

        for _, item in ipairs(summary_metrics) do
            local metric = state.data.totals[item[2]]

            if valid_metric(metric) then
                table.insert(cards, {
                    item[1],
                    metric.before,
                    metric.after,
                })
            end
        end

        ui.heading(document, "Changes summary")
        ui.comparison_cards(document, cards)
    end

    local function overview(document)
        summary(document)

        ui.heading(document, "Code structure")

        ui.segments(document, {
            { "  ■ Base snapshot", "muted" },
            { "    ■ Target snapshot", "blue" },
        })

        ui.add(document, "")

        for _, item in ipairs(structure_metrics) do
            local metric = state.data.totals[item[2]]

            if valid_metric(metric)
                and (metric.before ~= 0
                    or metric.after ~= 0) then

                ui.paired_bar(
                    document,
                    item[1],
                    metric.before,
                    metric.after
                )
            end
        end

        ui.heading(document, "Code quality")

        local columns = {
            {
                name = "  Metric",
                width = math.max(
                    12,
                    document.width - 44
                ),
            },
            {
                name = "Base",
                width = 12,
                right = true,
                color = "muted",
            },
            {
                name = "Target",
                width = 12,
                right = true,
            },
            {
                name = "Change",
                width = 14,
                right = true,
            },
        }

        ui.table_header(document, columns)

        for _, item in ipairs(quality_metrics) do
            local metric = state.data.totals[item[2]]

            if valid_metric(metric) then
                local row_columns = vim.deepcopy(columns)
                local change = delta(metric)

                row_columns[4].color = ui.change_color(
                    change
                )

                ui.table_row(document, row_columns, {
                    "  " .. item[1],
                    ui.number(metric.before),
                    ui.number(metric.after),
                    ui.delta(change),
                })
            end
        end

        ui.add(document, "")

        ui.add(
            document,
            "  Green = increase · Red = decrease",
            "muted"
        )

        ui.add(
            document,
            "  Changes do not indicate code quality by themselves.",
            "muted"
        )
    end

    local function sort_value(entry)
        if state.sort == "name" then
            return entry.name or ""
        end

        local metric = entry.metrics[state.metric]

        if not valid_metric(metric) then
            return nil
        end

        if state.sort == "absolute" then
            return math.abs(delta(metric))
        elseif state.sort == "percent" then
            return ui.change_percent(
                metric.before,
                metric.after
            )
        elseif state.sort == "delta" then
            return delta(metric)
        end

        return metric[state.sort]
    end

    local function get_entries()
        local entries = state.data[
            tabs[state.tab]:lower()
        ] or {}

        local result = {}

        for _, entry in ipairs(entries) do
            local metric = entry.metrics
                and entry.metrics[state.metric]

            if valid_metric(metric) then
                local changed = delta(metric) ~= 0
                    or entry.status == "added"
                    or entry.status == "removed"

                if not state.changed_only or changed then
                    table.insert(result, entry)
                end
            end
        end

        table.sort(result, function(a, b)
            local av = sort_value(a)
            local bv = sort_value(b)

            if av == nil and bv == nil then
                return a.name < b.name
            elseif av == nil then
                return false
            elseif bv == nil then
                return true
            end

            if av == bv then
                return a.name < b.name
            end

            if state.descending then
                return av > bv
            end

            return av < bv
        end)

        return result
    end

    local render

    local function details(document)
        local entries = get_entries()

        ui.heading(document, tabs[state.tab])

        ui.segments(document, {
            { "  Metric: ", "muted" },
            {
                get_label(metrics, state.metric),
                "cyan",
            },
            { "    [m] Change", "blue" },
        })

        ui.segments(document, {
            { "  Sort by: ", "muted" },
            {
                get_label(sorts, state.sort),
                "cyan",
            },
            {
                state.descending
                    and "  ↓ Descending"
                    or "  ↑ Ascending",
                "yellow",
            },
            { "    [S/d] Change", "blue" },
        })

        ui.segments(document, {
            { "  Filter: ", "muted" },
            {
                state.changed_only
                    and "Changed only"
                    or "All entries",
                "text",
            },
            {
                "    Entries: " .. #entries,
                "muted",
            },
        })

        ui.add(document, "")

        local columns = {
            {
                name = "  Name",
                width = math.max(
                    12,
                    document.width - 65
                ),
                color = "blue",
            },
            {
                name = "Base",
                width = 11,
                right = true,
                color = "muted",
            },
            {
                name = "Target",
                width = 11,
                right = true,
            },
            {
                name = "Change",
                width = 11,
                right = true,
            },
            {
                name = "Change %",
                width = 11,
                right = true,
            },
            {
                name = "Status",
                width = 11,
            },
        }

        ui.table_header(document, columns)

        for _, entry in ipairs(entries) do
            local metric = entry.metrics[state.metric]
            local change = delta(metric)

            local percentage = ui.change_percent(
                metric.before,
                metric.after
            )

            local id = tabs[state.tab]
                .. ":"
                .. entry.name

            local row_columns = vim.deepcopy(columns)

            row_columns[4].color = ui.change_color(change)
            row_columns[5].color = ui.change_color(change)

            local status = entry.status or (
                change ~= 0 and "changed" or "unchanged"
            )

            row_columns[6].color = status == "added"
                and "green"
                or status == "removed" and "red"
                or status == "changed" and "blue"
                or "muted"

            ui.table_row(document, row_columns, {
                "  "
                    .. (state.expanded[id] and "▾ " or "▸ ")
                    .. entry.name,
                ui.number(metric.before),
                ui.number(metric.after),
                ui.delta(change),
                ui.signed_percent(percentage),
                status,
            }, {
                expand = function()
                    state.expanded[id] =
                        not state.expanded[id]

                    render(id)
                end,

                jump = state.tab == 3
                    and function()
                        jump(entry.path or entry.name)
                    end
                    or nil,
            }, id)

            if state.expanded[id] then
                ui.add(document, "")

                ui.paired_bar(
                    document,
                    get_label(metrics, state.metric),
                    metric.before,
                    metric.after
                )

                for _, item in ipairs(metrics) do
                    local value = entry.metrics[item.key]

                    if item.key ~= state.metric
                        and valid_metric(value) then

                        local difference = delta(value)

                        ui.segments(document, {
                            { "      " },
                            {
                                ui.fit(item.label, 25),
                                "muted",
                            },
                            {
                                ui.fit(
                                    ui.number(value.before),
                                    10,
                                    true
                                ),
                                "muted",
                            },
                            { " → ", "muted" },
                            {
                                ui.fit(
                                    ui.number(value.after),
                                    10,
                                    true
                                ),
                                "text",
                            },
                            { "   " },
                            {
                                ui.delta(difference),
                                ui.change_color(difference),
                            },
                        })
                    end
                end

                ui.add(document, "")
                ui.separator(document)
            end
        end

        if #entries == 0 then
            ui.add(
                document,
                "  No entries matching the selected metric and filter",
                "muted"
            )
        end

        ui.add(document, "")

        ui.add(
            document,
            "  Change = Target - Base",
            "muted"
        )

        ui.add(
            document,
            "  Change % = Change / Base × 100",
            "muted"
        )

        ui.add(
            document,
            "  N/A = percentage unavailable for a zero base",
            "muted"
        )
    end

    render = function(preserve_id)
        if not valid() then
            return
        end

        preserve_id = preserve_id or selected_id()

        local width = vim.api.nvim_win_get_width(window.win)
        local document = ui.new(width - 2)

        header(document)

        if state.tab == 1 then
            overview(document)
        else
            details(document)
        end

        state.document = document

        ui.render(
            window,
            document,
            preserve_id
        )

        if state.tab == 1 then
            ui.footer(
                window,
                "1-4 Tabs · Tab Switch · s Swap snapshots · q Close"
            )
        else
            ui.footer(
                window,
                "1-4 Tabs · m Metric · S Sort · d Direction · f Filter · Enter Expand · o Source · s Swap · q Close"
            )
        end
    end

    local function map(key, callback)
        vim.keymap.set("n", key, callback, {
            buffer = window.buf,
            silent = true,
            nowait = true,
        })
    end

    local function set_tab(index)
        state.tab = index
        state.document = nil

        vim.api.nvim_win_set_cursor(
            window.win,
            { 1, 0 }
        )

        render()
    end

    for index = 1, #tabs do
        local tab = index

        map(tostring(tab), function()
            set_tab(tab)
        end)
    end

    map("<Tab>", function()
        set_tab(state.tab % #tabs + 1)
    end)

    map("<S-Tab>", function()
        set_tab((state.tab - 2) % #tabs + 1)
    end)

    map("m", function()
        if state.tab == 1 then
            return
        end

        local available = {}
        local entries = state.data[
            tabs[state.tab]:lower()
        ] or {}

        for _, item in ipairs(metrics) do
            for _, entry in ipairs(entries) do
                if entry.metrics
                    and valid_metric(
                        entry.metrics[item.key]
                    ) then

                    table.insert(available, item)
                    break
                end
            end
        end

        if #available == 0 then
            vim.notify(
                "No comparison metrics available",
                vim.log.levels.WARN
            )

            return
        end

        choose(
            "Comparison metric",
            available,
            state.metric,
            function(value)
                if valid() then
                    state.metric = value
                    render()
                end
            end
        )
    end)

    map("S", function()
        if state.tab == 1 then
            return
        end

        choose(
            "Sort comparison",
            sorts,
            state.sort,
            function(value)
                if valid() then
                    state.sort = value
                    render()
                end
            end
        )
    end)

    map("d", function()
        if state.tab == 1 then
            return
        end

        state.descending = not state.descending
        render()
    end)

    map("f", function()
        if state.tab == 1 then
            return
        end

        state.changed_only = not state.changed_only
        render()
    end)

    map("s", function()
        state.data = comparison.build(
            state.data.after,
            state.data.before
        )

        render()
    end)

    map("<CR>", function()
        local action = selected_action()

        if action and action.expand then
            action.expand()
        end
    end)

    map("o", function()
        local action = selected_action()

        if action and action.jump then
            action.jump()
        end
    end)

    map("q", function()
        window:close()
    end)

    map("<Esc>", function()
        window:close()
    end)

    vim.api.nvim_create_autocmd("VimResized", {
        buffer = window.buf,

        callback = function()
            vim.schedule(function()
                if valid() then
                    render()
                end
            end)
        end,
    })

    render()
end

return M
