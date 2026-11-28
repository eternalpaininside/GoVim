local M = {}

local comparison =
    require("go_tools.statistics.comparison")

local tabs = {
    "Overview",
    "Packages",
    "Files",
    "Languages",
}

local namespace = vim.api.nvim_create_namespace(
    "project_statistics_comparison"
)

local function number(value)
    if value % 1 == 0 then
        return string.format("%d", value)
    end

    return string.format("%.2f", value)
end

function M.open(before, after)
    local state = {
        tab = 1,
        changed_only = false,
        metric = "code",
        data = comparison.build(before, after),
    }

    local window = require("snacks").win({
        title = "Statistics Comparison",
        title_pos = "center",
        position = "float",
        width = 0.9,
        height = 0.85,
        border = "rounded",

        wo = {
            number = false,
            relativenumber = false,
            cursorline = true,
            wrap = false,
            signcolumn = "no",
        },

        bo = {
            buftype = "nofile",
            bufhidden = "wipe",
            swapfile = false,
        },
    })

    local function render()
        if not vim.api.nvim_win_is_valid(window.win) then
            return
        end

        local data = state.data

        local lines = {
            "  " .. table.concat(tabs, "  |  "),
            "",
            "  Active: " .. tabs[state.tab],
            "  Before: " .. os.date(
                "%Y-%m-%d %H:%M:%S",
                data.before.timestamp
            ),
            "  After:  " .. os.date(
                "%Y-%m-%d %H:%M:%S",
                data.after.timestamp
            ),
            "",
        }

        local marks = {}

        local width = vim.api.nvim_win_get_width(window.win)
        local name_width = math.max(12, width - 49)

        local function fit(value)
            if vim.fn.strdisplaywidth(value) > name_width then
                value = vim.fn.strcharpart(
                    value, 0, name_width - 1
                ) .. "…"
            end

            return value
                .. string.rep(" ", math.max(
                    0,
                    name_width - vim.fn.strdisplaywidth(value)
                ))
        end

        local function add(name, metric, status)
            if not metric then
                return
            end

            if state.changed_only and metric.delta == 0 then
                return
            end

            local delta = number(metric.delta)

            if metric.delta > 0 then
                delta = "+" .. delta
            end

            local line = string.format(
                "  %s %10s %10s %11s  %s",
                fit(name),
                number(metric.before),
                number(metric.after),
                delta,
                status or ""
            )

            table.insert(lines, line)

            table.insert(marks, {
                row = #lines - 1,
                group = metric.delta > 0
                    and "DiagnosticInfo"
                    or metric.delta < 0
                    and "DiagnosticWarn"
                    or "Comment",
            })
        end

        table.insert(lines, string.format(
            "  %s %10s %10s %11s",
            fit("Metric / Name"),
            "Before",
            "After",
            "Delta"
        ))

        table.insert(lines, string.rep("─", width - 2))

        if state.tab == 1 then
            local keys = vim.tbl_keys(data.totals)
            table.sort(keys)

            for _, key in ipairs(keys) do
                add(key, data.totals[key])
            end
        else
            local entries = data[
                tabs[state.tab]:lower()
            ]

            table.insert(lines, "  Metric: " .. state.metric)

            for _, entry in ipairs(entries) do
                add(
                    entry.name,
                    entry.metrics[state.metric],
                    entry.status
                )
            end
        end

        vim.list_extend(lines, {
            "",
            "  Tab Switch · m Metric · f Filter",
            "  s Swap · q Close",
        })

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

    map("m", function()
        vim.ui.select({
            "code",
            "lines",
            "comments",
            "functions",
            "methods",
            "complexity",
            "size",
        }, {
            prompt = "Comparison metric",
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
