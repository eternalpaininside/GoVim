local M = {}

local config = require("go_tools.statistics.config")
local history = require("go_tools.statistics.history")
local languages = require("go_tools.statistics.languages")

local tabs = {
    "Overview",
    "Packages",
    "Files",
    "History",
}

local namespace = vim.api.nvim_create_namespace(
    "project_statistics_view"
)

local function fit(value, width)
    value = tostring(value)

    while vim.fn.strdisplaywidth(value) > width do
        value = vim.fn.strcharpart(
            value,
            0,
            vim.fn.strchars(value) - 1
        )
    end

    return value .. string.rep(
        " ",
        math.max(0, width - vim.fn.strdisplaywidth(value))
    )
end

local function sorted(entries, state)
    local result = vim.list_extend({}, entries)

    table.sort(result, function(a, b)
        local key = state.sort

        local av = key == "name"
            and (a.path or a.name)
            or (a[key] or 0)

        local bv = key == "name"
            and (b.path or b.name)
            or (b[key] or 0)

        if av == bv then
            return (a.path or a.name)
                < (b.path or b.name)
        end

        if state.descending then
            return av > bv
        end

        return av < bv
    end)

    return result
end

local function matches(state, value)
    return state.filter == ""
        or value:lower():find(
            state.filter:lower(), 1, true
        ) ~= nil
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
        actions = {},
        snapshots = {},
    }

    for i, tab in ipairs(tabs) do
        if tab == (initial_tab or options.default_tab) then
            state.tab = i
        end
    end

    local source_window = vim.api.nvim_get_current_win()

    local window = require("snacks").win({
        title = "Project Statistics",
        title_pos = "center",
        position = "float",
        width = 0.92,
        height = 0.9,
        border = "rounded",

        wo = {
            number = false,
            relativenumber = false,
            cursorline = true,
            signcolumn = "no",
            wrap = false,
            foldcolumn = "0",
        },

        bo = {
            buftype = "nofile",
            bufhidden = "wipe",
            swapfile = false,
            filetype = "project-statistics",
        },
    })

    local function jump(path, row, col)
        window:close()

        if vim.api.nvim_win_is_valid(source_window) then
            vim.api.nvim_set_current_win(source_window)
        end

        vim.cmd.edit(vim.fn.fnameescape(
            vim.fs.joinpath(state.result.root, path)
        ))

        vim.api.nvim_win_set_cursor(0, {
            math.min(
                row or 1,
                vim.api.nvim_buf_line_count(0)
            ),
            col or 0,
        })
    end

    local function render()
        if not vim.api.nvim_win_is_valid(window.win) then
            return
        end

        local width =
            vim.api.nvim_win_get_width(window.win)

        local cursor =
            vim.api.nvim_win_get_cursor(window.win)

        local data = state.result
        local totals = data.totals

        local lines = {}
        local marks = {}

        state.actions = {}

        local function add(text, group, action)
            table.insert(lines, text)

            if group then
                table.insert(marks, {
                    row = #lines - 1,
                    group = group,
                })
            end

            if action then
                state.actions[#lines] = action
            end
        end

        local function separator()
            add(
                string.rep("─", width - 2),
                "Comment"
            )
        end

        local function heading(text)
            add("")
            add("  " .. text, "Title")
            separator()
        end

        local function metric(label, value)
            add(string.format(
                "  %-30s %s",
                label,
                tostring(value)
            ))
        end

        local function toggle(key)
            state.expanded[key] = not state.expanded[key]
            render()
        end

        local function file_row(file, indent)
            local key = "file:" .. file.path

            local arrow = state.expanded[key]
                and "▾ "
                or "▸ "

            local name_width = math.max(12, width - 46)

            add(string.format(
                "%s %8d %8d %8d %8d",
                fit(
                    string.rep(" ", indent)
                        .. arrow
                        .. file.path,
                    name_width
                ),
                file.code,
                file.comments,
                file.blank,
                file.complexity
            ), nil, {
                expand = function()
                    toggle(key)
                end,

                jump = function()
                    jump(file.path)
                end,
            })

            if state.expanded[key] then
                for _, symbol in ipairs(file.symbols or {}) do
                    add(string.format(
                        "%s%s %s  [L:%d C:%s]",
                        string.rep(" ", indent + 4),
                        symbol.kind,
                        symbol.name,
                        symbol.length,
                        symbol.complexity or "-"
                    ), "Identifier", {
                        jump = function()
                            jump(
                                file.path,
                                symbol.row,
                                symbol.col
                            )
                        end,
                    })
                end
            end
        end

        local labels = {}

        for i, tab in ipairs(tabs) do
            labels[i] = i == state.tab
                and "[" .. tab .. "]"
                or tab
        end

        add("  " .. table.concat(labels, "   "), "Title")
        add("  " .. data.root, "Comment")
        separator()

        if state.tab == 1 then
            heading("General")

            metric("Files", totals.files)
            metric("Directories", totals.directories)
            metric("Packages", totals.packages)
            metric("Total lines", totals.lines)
            metric("Code lines", totals.code)
            metric("Comment lines", totals.comments)
            metric("Blank lines", totals.blank)

            metric("Source size", string.format(
                "%.2f KiB",
                totals.size / 1024
            ))

            heading("Language distribution")

            for _, language in ipairs(data.languages) do
                local group = "ProjectStatsLang_"
                    .. language.name:gsub("%W", "_")

                vim.api.nvim_set_hl(0, group, {
                    fg = languages.get_color(language.name),
                })

                local bar_width = math.max(
                    5, math.min(30, width - 50)
                )

                local filled = math.floor(
                    language.percent / 100 * bar_width
                )

                add(string.format(
                    "  %s %s%s %6.2f%% %8d",
                    fit(language.name, 16),
                    string.rep("█", filled),
                    string.rep("░", bar_width - filled),
                    language.percent,
                    language.lines
                ), group)
            end

            heading("Go declarations")

            for _, key in ipairs({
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
            }) do
                metric(key, totals[key])
            end

            heading("Code metrics")

            metric("Average complexity", string.format(
                "%.2f", totals.average_complexity
            ))

            metric("Maximum complexity",
                totals.max_complexity)

            metric("Average function length", string.format(
                "%.2f", totals.average_function_length
            ))

            metric("Maximum function length",
                totals.max_function_length)

            metric("Comment ratio", string.format(
                "%.2f%%", totals.comment_ratio
            ))

            metric("Test-to-code ratio",
                totals.test_ratio_available
                    and string.format("%.2f%%", totals.test_ratio)
                    or "N/A"
            )

            heading("Dependencies")

            if data.dependencies then
                metric("Direct", data.dependencies.direct)
                metric("Indirect", data.dependencies.indirect)
                metric("Total", data.dependencies.total)
            else
                metric("Status", "Unavailable")
            end

            heading("Git")

            if data.git then
                metric("Branch", data.git.branch or "N/A")
                metric("Commit", data.git.commit or "N/A")
                metric("Commits", data.git.commits or "N/A")
                metric("Authors", data.git.authors or "N/A")
                metric("Working tree", data.git.dirty
                    and "Modified" or "Clean")
            else
                metric("Status", "Unavailable")
            end

            heading("Largest files")

            for i = 1, math.min(10, #data.largest_files) do
                local file = data.largest_files[i]

                add(string.format(
                    "  %5d  %s",
                    file.code,
                    file.path
                ), nil, {
                    jump = function()
                        jump(file.path)
                    end,
                })
            end

            heading("Most complex functions")

            for i = 1, math.min(
                10, #data.complex_functions
            ) do
                local symbol = data.complex_functions[i]

                add(string.format(
                    "  C:%-4d L:%-4d %s  %s:%d",
                    symbol.complexity,
                    symbol.length,
                    symbol.name,
                    symbol.path,
                    symbol.row
                ), nil, {
                    jump = function()
                        jump(
                            symbol.path,
                            symbol.row,
                            symbol.col
                        )
                    end,
                })
            end

            heading("Analysis information")

            metric("Analyzed files", data.report.scanned or 0)
            metric("Cached files", data.report.cached or 0)
            metric("Skipped files", data.report.skipped or 0)
            metric("Unparsed files", #data.unparsed)
            metric("Errors", #(data.report.errors or {}))

            for _, failure in ipairs(data.report.errors or {}) do
                add(
                    "  " .. failure.path .. ": " .. failure.message,
                    "DiagnosticWarn"
                )
            end

        elseif state.tab == 2 then
            heading("Packages")

            for _, package in ipairs(sorted(
                data.packages, state
            )) do
                local name = package.path
                    .. " (" .. package.name .. ")"

                local key = "package:" .. name

                if matches(state, name) then
                    local arrow = state.expanded[key]
                        and "▾ "
                        or "▸ "

                    add(string.format(
                        "  %s %s  [Files:%d Code:%d]",
                        arrow,
                        name,
                        package.files,
                        package.code
                    ), "Directory", {
                        expand = function()
                            toggle(key)
                        end,
                    })

                    if state.expanded[key] then
                        for _, file in ipairs(sorted(
                            package.entries, state
                        )) do
                            file_row(file, 4)
                        end
                    end
                end
            end

        elseif state.tab == 3 then
            heading("Files")

            add(string.format(
                "%s %8s %8s %8s %8s",
                fit("  File", math.max(12, width - 46)),
                "Code",
                "Comments",
                "Blank",
                "Complex"
            ), "Comment")

            for _, file in ipairs(sorted(
                data.files, state
            )) do
                if matches(state, file.path) then
                    file_row(file, 2)
                end
            end

        elseif state.tab == 4 then
            heading("Project history")

            state.snapshots = history.list(data.root)

            local maximum = 1

            for _, entry in ipairs(state.snapshots) do
                maximum = math.max(
                    maximum,
                    entry.totals.code
                )
            end

            for i, entry in ipairs(state.snapshots) do
                local older = state.snapshots[i + 1]

                local delta = older
                    and entry.totals.code - older.totals.code
                    or 0

                local bar_width = math.max(
                    5, math.min(20, width - 65)
                )

                local bar = math.floor(
                    entry.totals.code / maximum * bar_width
                )

                add(string.format(
                    "  %s %s %8d %+8d %s",
                    os.date("%Y-%m-%d %H:%M", entry.timestamp),
                    fit(entry.name or "Snapshot", 16),
                    entry.totals.code,
                    delta,
                    string.rep("█", bar)
                ), nil, {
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
                })
            end

            if #state.snapshots == 0 then
                add("  No snapshots", "Comment")
            end
        end

        separator()

        add(
            "  Tab Switch · Enter Expand/Open · o Source",
            "Comment"
        )

        add(
            "  r Refresh · s Sort · f Filter · d Direction",
            "Comment"
        )

        add(
            "  S Save · c Compare · e Export · C Settings · q Close",
            "Comment"
        )

        if state.tab == 4 then
            add(
                "  D Delete snapshot · R Rename snapshot",
                "Comment"
            )
        end

        vim.bo[window.buf].modifiable = true

        vim.api.nvim_buf_set_lines(
            window.buf, 0, -1, false, lines
        )

        vim.api.nvim_buf_clear_namespace(
            window.buf, namespace, 0, -1
        )

        for _, mark in ipairs(marks) do
            vim.api.nvim_buf_set_extmark(
                window.buf,
                namespace,
                mark.row,
                0,
                { line_hl_group = mark.group }
            )
        end

        vim.bo[window.buf].modifiable = false

        vim.api.nvim_win_set_cursor(window.win, {
            math.min(cursor[1], #lines),
            0,
        })
    end

    local function selected()
        local row =
            vim.api.nvim_win_get_cursor(window.win)[1]

        return state.actions[row]
    end

    local function map(key, callback)
        vim.keymap.set("n", key, callback, {
            buffer = window.buf,
            silent = true,
            nowait = true,
        })
    end

    map("<Tab>", function()
        state.tab = state.tab % #tabs + 1
        render()
    end)

    map("<S-Tab>", function()
        state.tab = (state.tab - 2) % #tabs + 1
        render()
    end)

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

    map("r", function()
        callbacks.refresh(state.result.root, function(data)
            if data then
                state.result = data
                render()
            end
        end)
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
        }, function(key)
            if key then
                state.sort = key
                render()
            end
        end)
    end)

    map("d", function()
        state.descending = not state.descending
        render()
    end)

    map("f", function()
        vim.ui.input({
            prompt = "Filter: ",
            default = state.filter,
        }, function(value)
            if value ~= nil then
                state.filter = value
                render()
            end
        end)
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
            prompt = "Delete statistics snapshot?",
        }, function(choice)
            if choice == "Delete" then
                local ok, err =
                    history.delete(action.snapshot)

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

    render()
end

return M
