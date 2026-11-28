local M = {}

local ui = require("go_tools.statistics.ui")
local comparison = require("go_tools.statistics.comparison")

local tabs = {
    "Overview",
    "Packages",
    "Files",
    "Languages",
}

local labels = {
    files = "Files",
    packages = "Packages",
    directories = "Directories",
    lines = "Total lines",
    code = "Code lines",
    comments = "Comment lines",
    blank = "Blank lines",
    functions = "Functions",
    methods = "Methods",
    structs = "Structs",
    interfaces = "Interfaces",
    types = "Other types",
    constants = "Constants",
    variables = "Variables",
    tests = "Tests",
    benchmarks = "Benchmarks",
    fuzz_tests = "Fuzz tests",
    complexity = "Total complexity",
    average_complexity = "Average complexity",
    max_complexity = "Maximum complexity",
    function_lines = "Function lines",
    average_function_length = "Average function length",
    max_function_length = "Maximum function length",
    comment_ratio = "Comment ratio (%)",
    test_ratio = "Test-to-code ratio (%)",
    test_code = "Test code",
    production_code = "Production code",
    size = "Source size (bytes)",
}

local overview_order = {
    "files",
    "packages",
    "directories",
    "lines",
    "code",
    "comments",
    "blank",
    "functions",
    "methods",
    "structs",
    "interfaces",
    "types",
    "constants",
    "variables",
    "tests",
    "benchmarks",
    "fuzz_tests",
    "complexity",
    "average_complexity",
    "max_complexity",
    "function_lines",
    "average_function_length",
    "max_function_length",
    "comment_ratio",
    "test_ratio",
    "test_code",
    "production_code",
    "size",
}

function M.open(before, after)
    local state = {
        tab = 1,
        changed_only = false,
        metric = "code",
        sort = "delta",
        descending = true,
        data = comparison.build(before, after),
        document = nil,
    }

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

        local row = vim.api.nvim_win_get_cursor(window.win)[1]

        return state.document.ids[row]
    end

    local function render()
        if not valid() then
            return
        end

        local id = selected_id()

        local width = vim.api.nvim_win_get_width(window.win)

        local document = ui.new(width - 2)
        local data = state.data

        local segments = { { "  " } }

        for index, tab in ipairs(tabs) do
            table.insert(segments, {
                " " .. tab .. " ",
                state.tab == index
                    and "active"
                    or "muted",
            })

            table.insert(segments, { "  " })
        end

        ui.segments(document, segments)
        ui.separator(document)

        ui.segments(document, {
            { "  Before: ", "muted" },
            {
                os.date(
                    "%Y-%m-%d %H:%M:%S",
                    data.before.timestamp
                ),
                "purple",
            },
            { "   " },
            {
                data.before.snapshot_name or "",
                "text",
            },
        })

        ui.segments(document, {
            { "  After:  ", "muted" },
            {
                os.date(
                    "%Y-%m-%d %H:%M:%S",
                    data.after.timestamp
                ),
                "cyan",
            },
            { "   " },
            {
                data.after.snapshot_name or "",
                "text",
            },
        })

        ui.heading(document, "Changes summary")

        ui.cards(document, {
            {
                "Code lines",
                ui.delta(data.totals.code.delta),
                "cyan",
            },
            {
                "Files",
                ui.delta(data.totals.files.delta),
                "purple",
            },
            {
                "Functions",
                ui.delta(data.totals.functions.delta),
                "blue",
            },
        })

        ui.add(document, "")

        ui.segments(document, {
            { "  Metric: ", "muted" },
            { labels[state.metric] or state.metric, "cyan" },
            { "   Filter: ", "muted" },
            {
                state.changed_only
                    and "Changed only"
                    or "All",
                "text",
            },
            { "   Sort: ", "muted" },
            {
                state.sort
                    .. (state.descending and " ↓" or " ↑"),
                "yellow",
            },
        })

        ui.add(document, "")

        local columns = {
            {
                name = "  Metric / Name",
                width = math.max(12, document.width - 56),
            },
            {
                name = "Before",
                width = 12,
                right = true,
                color = "muted",
            },
            {
                name = "After",
                width = 12,
                right = true,
                color = "text",
            },
            {
                name = "Delta",
                width = 12,
                right = true,
            },
            {
                name = "Status",
                width = 12,
            },
        }

        ui.table_header(document, columns)

        local function add(name, metric, status, row_id)
            if not metric then
                return
            end

            if state.changed_only and metric.delta == 0 then
                return
            end

            local row_columns = vim.deepcopy(columns)

            row_columns[4].color = metric.delta > 0
                and "cyan"
                or metric.delta < 0 and "yellow"
                or "muted"

            row_columns[5].color = status == "added"
                and "green"
                or status == "removed" and "red"
                or status == "changed" and "blue"
                or "muted"

            ui.table_row(document, row_columns, {
                "  " .. name,
                ui.number(metric.before),
                ui.number(metric.after),
                ui.delta(metric.delta),
                status or "",
            }, nil, row_id)
        end

        if state.tab == 1 then
            for _, key in ipairs(overview_order) do
                add(
                    labels[key] or key,
                    data.totals[key],
                    nil,
                    "metric:" .. key
                )
            end
        else
            local entries = vim.list_extend(
                {},
                data[tabs[state.tab]:lower()]
            )

            table.sort(entries, function(a, b)
                local av
                local bv

                if state.sort == "name" then
                    av = a.name
                    bv = b.name
                else
                    local am = a.metrics[state.metric] or {}
                    local bm = b.metrics[state.metric] or {}

                    av = am[state.sort] or 0
                    bv = bm[state.sort] or 0
                end

                if av == bv then
                    return a.name < b.name
                end

                if state.descending then
                    return av > bv
                else
                    return av < bv
                end
            end)

            for _, entry in ipairs(entries) do
                add(
                    entry.name,
                    entry.metrics[state.metric],
                    entry.status,
                    "entry:" .. entry.name
                )
            end
        end

        state.document = document

        ui.render(window, document, id)

        ui.footer(
            window,
            "Tab Switch · m Metric · f Filter · s Swap · S Sort · d Direction · q Close"
        )
    end

    local function map(key, callback)
        vim.keymap.set("n", key, callback, {
            buffer = window.buf,
            silent = true,
            nowait = true,
        })
    end

    local function switch(direction)
        state.tab = (state.tab - 1 + direction)
            % #tabs + 1

        state.document = nil

        vim.api.nvim_win_set_cursor(window.win, { 1, 0 })

        render()
    end

    map("<Tab>", function()
        switch(1)
    end)

    map("<S-Tab>", function()
        switch(-1)
    end)

    map("f", function()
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

    map("d", function()
        state.descending = not state.descending
        render()
    end)

    map("S", function()
        vim.ui.select({
            "name",
            "before",
            "after",
            "delta",
        }, {
            prompt = "Sort comparison by",
        }, function(value)
            if value then
                state.sort = value
                render()
            end
        end)
    end)

    map("m", function()
        vim.ui.select({
            "code",
            "lines",
            "comments",
            "blank",
            "functions",
            "methods",
            "structs",
            "interfaces",
            "complexity",
            "size",
        }, {
            prompt = "Comparison metric",

            format_item = function(item)
                return labels[item] or item
            end,
        }, function(metric)
            if metric then
                state.metric = metric
                render()
            end
        end)
    end)

    map("q", function()
        window:close()
    end)

    render()
end

return M
