local M = {}

local ui = require("go_tools.statistics.ui")
local config = require("go_tools.statistics.config")
local history = require("go_tools.statistics.history")
local languages = require("go_tools.statistics.languages")

local tabs = {
    "Overview",
    "Packages",
    "Files",
    "History",
}

local sort_labels = {
    name = "Name",
    code = "Code lines",
    lines = "Total lines",
    comments = "Comments",
    complexity = "Complexity",
    size = "Size",
}

local function identity(entry)
    return (entry.path or "")
        .. ":"
        .. (entry.name or "")
end

local function sorted(entries, state)
    local result = vim.list_extend({}, entries)

    table.sort(result, function(a, b)
        local av
        local bv

        if state.sort == "name" then
            av = identity(a)
            bv = identity(b)
        else
            av = a[state.sort] or 0
            bv = b[state.sort] or 0
        end

        if av == bv then
            return identity(a) < identity(b)
        end

        if state.descending then
            return av > bv
        else
            return av < bv
        end
    end)

    return result
end

local function matches(state, value)
    return state.filter == ""
        or value:lower():find(
            state.filter:lower(), 1, true
        ) ~= nil
end

local function percent(value)
    return string.format("%.2f%%", value or 0)
end

local function decimal(value)
    return string.format("%.2f", value or 0)
end

function M.open(result, callbacks, initial_tab)
    local options = config.get()

    local state = {
        result = result,
        tab = 1,
        sort = options.default_sort,
        descending = options.descending,
        filter = "",
        expanded = {},
        document = nil,
    }

    for index, tab in ipairs(tabs) do
        if tab == (initial_tab or options.default_tab) then
            state.tab = index
        end
    end

    local source_window = vim.api.nvim_get_current_win()

    local window = ui.window(
        "Project Statistics",
        "project-statistics"
    )

    local function valid()
        return vim.api.nvim_win_is_valid(window.win)
    end

    local function selected()
        if not valid() or not state.document then
            return nil
        end

        local row = vim.api.nvim_win_get_cursor(window.win)[1]

        return state.document.actions[row]
    end

    local function selected_id()
        if not valid() or not state.document then
            return nil
        end

        local row = vim.api.nvim_win_get_cursor(window.win)[1]

        return state.document.ids[row]
    end

    local function jump(path, row, col)
        local absolute = vim.fs.joinpath(
            state.result.root, path
        )

        if vim.fn.filereadable(absolute) ~= 1 then
            vim.notify(
                "Source file no longer exists",
                vim.log.levels.WARN
            )
            return
        end

        window:close()

        if vim.api.nvim_win_is_valid(source_window) then
            vim.api.nvim_set_current_win(source_window)
        end

        vim.cmd.edit(vim.fn.fnameescape(absolute))

        row = math.max(
            1,
            math.min(
                row or 1,
                vim.api.nvim_buf_line_count(0)
            )
        )

        local line = vim.api.nvim_buf_get_lines(
            0, row - 1, row, false
        )[1] or ""

        vim.api.nvim_win_set_cursor(0, {
            row,
            math.min(col or 0, #line),
        })
    end

    local render

    local function toggle(id)
        state.expanded[id] = not state.expanded[id]
        render(id)
    end

    local function header(document)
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

        ui.segments(document, {
            { "  " },
            {
                vim.fs.basename(state.result.root),
                "title",
            },
            { "  ·  ", "muted" },
            {
                state.result.git
                    and state.result.git.branch
                    or "No Git",
                "purple",
            },
            { "  ·  ", "muted" },
            {
                os.date(
                    "%Y-%m-%d %H:%M",
                    state.result.timestamp
                ),
                "muted",
            },
        })

        ui.separator(document)
    end

    local function overview(document)
        local data = state.result
        local totals = data.totals

        ui.heading(document, "Project overview")

        ui.cards(document, {
            { "Total lines", totals.lines, "cyan" },
            { "Code lines", totals.code, "blue" },
            { "Comment lines", totals.comments, "green" },
            { "Blank lines", totals.blank, "muted" },
            { "Files", totals.files, "purple" },
            { "Packages", totals.packages, "purple" },
        })

        ui.segments(document, {
            { "  Directories: ", "muted" },
            { ui.number(totals.directories), "text" },
            { "    Source size: ", "muted" },
            {
                string.format("%.2f KiB", totals.size / 1024),
                "text",
            },
        })

        ui.heading(document, "Language distribution")

        local bar_width = math.max(
            5,
            math.min(48, document.width - 48)
        )

        for _, language in ipairs(data.languages) do
            local color = languages.get_color(language.name)

            local group = "lang_"
                .. language.name:gsub("%W", "_")

            vim.api.nvim_set_hl(
                0,
                "ProjectStats_" .. group,
                { fg = color }
            )

            ui.segments(document, {
                { "  " },
                { ui.fit(language.name, 18), group },
                { ui.bar(language.percent, 100, bar_width), group },
                { "  " },
                { ui.fit(percent(language.percent), 8, true), "text" },
                { "  " },
                { ui.fit(ui.number(language.lines), 10, true), "muted" },
            })
        end

        ui.heading(document, "Go declarations")

        ui.cards(document, {
            { "Functions", totals.functions },
            { "Methods", totals.methods },
            { "Structs", totals.structs },
            { "Interfaces", totals.interfaces },
            { "Other types", totals.types },
            { "Constants", totals.constants },
            { "Variables", totals.variables },
            { "Tests", totals.tests, "green" },
            { "Benchmarks", totals.benchmarks, "green" },
            { "Fuzz tests", totals.fuzz_tests, "green" },
        })

        ui.heading(document, "Code metrics")

        ui.cards(document, {
            {
                "Average complexity",
                decimal(totals.average_complexity),
                "yellow",
            },
            {
                "Maximum complexity",
                totals.max_complexity,
                "yellow",
            },
            {
                "Average function length",
                decimal(totals.average_function_length),
            },
            {
                "Maximum function length",
                totals.max_function_length,
            },
            {
                "Comment ratio",
                percent(totals.comment_ratio),
                "green",
            },
            {
                "Test-to-code ratio",
                totals.test_ratio_available
                    and percent(totals.test_ratio)
                    or "N/A",
                "purple",
            },
        })

        if data.dependencies then
            ui.heading(document, "Dependencies")

            ui.cards(document, {
                { "Direct", data.dependencies.direct },
                { "Indirect", data.dependencies.indirect },
                { "Total", data.dependencies.total },
            })
        end

        if data.git then
            ui.heading(document, "Git statistics")

            ui.cards(document, {
                { "Commits", data.git.commits },
                { "Authors", data.git.authors },
                {
                    "Working tree",
                    data.git.dirty == nil and "N/A"
                        or data.git.dirty and "Modified"
                        or "Clean",
                    data.git.dirty and "yellow" or "green",
                },
            })

            ui.segments(document, {
                { "  Branch: ", "muted" },
                { data.git.branch or "N/A", "purple" },
                { "    Commit: ", "muted" },
                { data.git.commit or "N/A", "text" },
            })
        end

        ui.heading(document, "Largest files")

        local columns = {
            {
                name = "  File",
                width = math.max(12, document.width - 24),
            },
            {
                name = "Code",
                width = 10,
                right = true,
                color = "cyan",
            },
            {
                name = "Total",
                width = 10,
                right = true,
                color = "muted",
            },
        }

        ui.table_header(document, columns)

        for index = 1, math.min(
            10, #data.largest_files
        ) do
            local file = data.largest_files[index]

            ui.table_row(document, columns, {
                "  " .. file.path,
                ui.number(file.code),
                ui.number(file.lines),
            }, {
                jump = function()
                    jump(file.path)
                end,
            }, "largest:" .. file.path)
        end

        ui.heading(document, "Most complex functions")

        local function_columns = {
            {
                name = "  Function / Location",
                width = math.max(12, document.width - 22),
            },
            {
                name = "CC",
                width = 9,
                right = true,
                color = "yellow",
            },
            {
                name = "Length",
                width = 9,
                right = true,
                color = "cyan",
            },
        }

        ui.table_header(document, function_columns)

        for index = 1, math.min(
            10, #data.complex_functions
        ) do
            local symbol = data.complex_functions[index]

            ui.table_row(document, function_columns, {
                "  " .. symbol.name
                    .. "  ·  "
                    .. symbol.path
                    .. ":" .. symbol.row,
                ui.number(symbol.complexity),
                ui.number(symbol.length),
            }, {
                jump = function()
                    jump(symbol.path, symbol.row, symbol.col)
                end,
            }, "complex:" .. symbol.path .. ":" .. symbol.row)
        end

        ui.heading(document, "Analysis information")

        ui.cards(document, {
            { "Analyzed files", data.report.scanned or 0 },
            { "Cached files", data.report.cached or 0, "green" },
            { "Skipped files", data.report.skipped or 0 },
            { "Unparsed files", #data.unparsed, "yellow" },
            { "Errors", #(data.report.errors or {}), "red" },
        })

        for _, failure in ipairs(data.report.errors or {}) do
            ui.add(
                document,
                "  " .. failure.path .. ": " .. failure.message,
                "red"
            )
        end
    end

    local function table_columns(document)
        local name_width = math.max(
            12,
            document.width - 47
        )

        return {
            {
                name = "  Package / File",
                width = name_width,
                color = "text",
            },
            {
                name = "Code",
                width = 9,
                right = true,
                color = "cyan",
            },
            {
                name = "Comments",
                width = 10,
                right = true,
                color = "green",
            },
            {
                name = "Blank",
                width = 8,
                right = true,
                color = "muted",
            },
            {
                name = "CC",
                width = 8,
                right = true,
                color = "yellow",
            },
        }
    end

    local function metric_row(
        document, columns, name, entry, action, id, color
    )
        local row_columns = vim.deepcopy(columns)

        row_columns[1].color = color or "text"

        ui.table_row(document, row_columns, {
            name,
            ui.number(entry.code),
            ui.number(entry.comments),
            ui.number(entry.blank),
            ui.number(entry.complexity),
        }, action, id)
    end

    local function file_row(document, columns, file, nested)
        local id = "file:" .. file.path

        local arrow = state.expanded[id]
            and "▾ "
            or "▸ "

        local name = nested
            and vim.fs.basename(file.path)
            or file.path

        local indent = nested and "    " or "  "

        metric_row(
            document,
            columns,
            indent .. arrow .. name,
            file,
            {
                expand = function()
                    toggle(id)
                end,

                jump = function()
                    jump(file.path)
                end,
            },
            id
        )

        if not state.expanded[id] then
            return
        end

        if #(file.symbols or {}) == 0 then
            ui.add(
                document,
                indent .. "    No declarations",
                "muted"
            )
            return
        end

        for _, symbol in ipairs(file.symbols or {}) do
            local symbol_id = id
                .. ":" .. symbol.row
                .. ":" .. symbol.col

            ui.segments(document, {
                { indent .. "    " },
                {
                    ui.fit(symbol.kind, 12),
                    "purple",
                },
                { symbol.name, "text" },
                { "  Length: ", "muted" },
                { tostring(symbol.length), "cyan" },
                { "  CC: ", "muted" },
                { tostring(symbol.complexity or "—"), "yellow" },
            }, {
                jump = function()
                    jump(
                        file.path,
                        symbol.row,
                        symbol.col
                    )
                end,
            }, symbol_id)
        end
    end

    local function sort_header(document)
        ui.add(document, "")

        ui.segments(document, {
            { "  Sort: ", "muted" },
            {
                sort_labels[state.sort] or state.sort,
                "cyan",
            },
            { "   Direction: ", "muted" },
            {
                state.descending
                    and "↓ Descending"
                    or "↑ Ascending",
                "yellow",
            },
            { "   Filter: ", "muted" },
            {
                state.filter ~= ""
                    and state.filter
                    or "All",
                "text",
            },
        })

        ui.add(
            document,
            "  CC = Cyclomatic complexity (sum)",
            "muted"
        )

        ui.add(document, "")
    end

    local function packages(document)
        sort_header(document)

        local columns = table_columns(document)

        ui.table_header(document, columns)

        for _, package in ipairs(sorted(
            state.result.packages, state
        )) do
            local name = package.path
                .. " (" .. package.name .. ")"

            local id = "package:" .. identity(package)

            local visible = matches(state, name)

            if not visible then
                for _, file in ipairs(package.entries) do
                    if matches(state, file.path) then
                        visible = true
                        break
                    end
                end
            end

            if visible then
                local arrow = state.expanded[id]
                    and "▾ "
                    or "▸ "

                metric_row(
                    document,
                    columns,
                    "  " .. arrow .. name,
                    package,
                    {
                        expand = function()
                            toggle(id)
                        end,
                    },
                    id,
                    "blue"
                )

                if state.expanded[id] then
                    for _, file in ipairs(sorted(
                        package.entries, state
                    )) do
                        if matches(state, name)
                            or matches(state, file.path) then

                            file_row(
                                document,
                                columns,
                                file,
                                true
                            )
                        end
                    end
                end
            end
        end
    end

    local function files(document)
        sort_header(document)

        local columns = table_columns(document)

        columns[1].name = "  File"

        ui.table_header(document, columns)

        for _, file in ipairs(sorted(
            state.result.files, state
        )) do
            if matches(state, file.path) then
                file_row(
                    document,
                    columns,
                    file,
                    false
                )
            end
        end
    end

    local function history_view(document)
        local snapshots = history.list(state.result.root)

        ui.heading(document, "Project growth · Code lines")

        local points = {}

        for index = #snapshots, 1, -1 do
            local entry = snapshots[index]

            table.insert(points, {
                value = entry.totals.code,
                label = os.date("%d %b", entry.timestamp),
            })
        end

        ui.chart(document, points, 8)

        ui.heading(document, "Snapshots")

        local columns = {
            {
                name = "  Date",
                width = 20,
                color = "muted",
            },
            {
                name = "Name",
                width = math.max(12, document.width - 61),
            },
            {
                name = "Code",
                width = 10,
                right = true,
                color = "cyan",
            },
            {
                name = "Delta",
                width = 10,
                right = true,
            },
            {
                name = "Commit",
                width = 11,
                color = "purple",
            },
        }

        ui.table_header(document, columns)

        for index, entry in ipairs(snapshots) do
            local older = snapshots[index + 1]

            local delta = older
                and entry.totals.code - older.totals.code
                or 0

            local row_columns = vim.deepcopy(columns)

            row_columns[4].color = delta > 0
                and "green"
                or delta < 0 and "yellow"
                or "muted"

            ui.table_row(document, row_columns, {
                "  " .. os.date(
                    "%Y-%m-%d %H:%M",
                    entry.timestamp
                ),
                entry.name or "Snapshot",
                ui.number(entry.totals.code),
                older and ui.delta(delta) or "—",
                entry.git and entry.git.commit or "—",
            }, {
                snapshot = entry,

                jump = function()
                    local snapshot, err = history.load(entry)

                    if not snapshot then
                        vim.notify(err, vim.log.levels.ERROR)
                        return
                    end

                    state.result = snapshot
                    state.tab = 1

                    render()
                end,
            }, "snapshot:" .. entry.id)
        end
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
        elseif state.tab == 2 then
            packages(document)
        elseif state.tab == 3 then
            files(document)
        else
            history_view(document)
        end

        state.document = document

        ui.render(window, document, preserve_id)

        if state.tab == 4 then
            ui.footer(
                window,
                "Tab Switch · Enter Open · S Save · c Compare · R Rename · D Delete · q Close"
            )
        elseif state.tab == 2 or state.tab == 3 then
            ui.footer(
                window,
                "Tab Switch · Enter Expand · o Source · s Sort · d Direction · f Filter · r Refresh · q Close"
            )
        else
            ui.footer(
                window,
                "Tab Switch · r Refresh · S Save · c Compare · e Export · C Settings · q Close"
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

    local function switch_tab(direction)
        state.tab = (state.tab - 1 + direction)
            % #tabs + 1

        state.document = nil

        vim.api.nvim_win_set_cursor(window.win, { 1, 0 })

        render()
    end

    map("<Tab>", function()
        switch_tab(1)
    end)

    map("<S-Tab>", function()
        switch_tab(-1)
    end)

    for index = 1, #tabs do
        local tab = index

        map(tostring(tab), function()
            state.tab = tab
            state.document = nil

            vim.api.nvim_win_set_cursor(window.win, { 1, 0 })

            render()
        end)
    end

    map("<CR>", function()
        local action = selected()

        if action then
            if action.expand then
                action.expand()
            elseif action.jump then
                action.jump()
            end
        end
    end)

    map("o", function()
        local action = selected()

        if action and action.jump then
            action.jump()
        end
    end)

    map("s", function()
        vim.ui.select({
            "name",
            "code",
            "lines",
            "comments",
            "complexity",
            "size",
        }, {
            prompt = "Sort by",

            format_item = function(item)
                return sort_labels[item]
            end,
        }, function(value)
            if value and valid() then
                state.sort = value
                render()
            end
        end)
    end)

    map("d", function()
        if state.tab ~= 2 and state.tab ~= 3 then
            return
        end

        local id = selected_id()

        state.descending = not state.descending

        render(id)
    end)

    map("f", function()
        vim.ui.input({
            prompt = "Filter: ",
            default = state.filter,
        }, function(value)
            if value ~= nil and valid() then
                state.filter = value
                render()
            end
        end)
    end)

    map("r", function()
        callbacks.refresh(
            state.result.root,
            function(data)
                if data and valid() then
                    state.result = data
                    render()
                end
            end
        )
    end)

    map("S", function()
        callbacks.save(state.result, render)
    end)

    map("c", function()
        callbacks.compare(state.result.root)
    end)

    map("e", function()
        callbacks.export(state.result)
    end)

    map("C", function()
        callbacks.configure()
    end)

    map("D", function()
        local action = selected()

        if not action or not action.snapshot then
            return
        end

        vim.ui.select({
            "Cancel",
            "Delete",
        }, {
            prompt = "Delete snapshot?",
        }, function(choice)
            if choice == "Delete" then
                local ok, err = history.delete(action.snapshot)

                if not ok then
                    vim.notify(err, vim.log.levels.ERROR)
                end

                render()
            end
        end)
    end)

    map("R", function()
        local action = selected()

        if not action or not action.snapshot then
            return
        end

        vim.ui.input({
            prompt = "Snapshot name: ",
            default = action.snapshot.name or "",
        }, function(name)
            if name and name ~= "" then
                local ok, err = history.rename(
                    action.snapshot, name
                )

                if not ok then
                    vim.notify(err, vim.log.levels.ERROR)
                end

                render()
            end
        end)
    end)

    map("q", function()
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
