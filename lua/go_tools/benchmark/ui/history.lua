local M = {}

local benchstat = require("go_tools.benchmark.benchstat")

function M.tab(state, callbacks)
    return {
        id = "history",
        label = "History",
        navigation = "selectable",

        components = function()
            return {
                {
                    type = "heading",
                    text = "SAVED BENCHMARK RESULTS",
                },
                {
                    type = "table",
                    id = "benchmark_history",

                    rows = benchstat.list(state.run.cwd),
                    row_id = "path",
                    row_separators = true,

                    columns = {
                        {
                            key = "name",
                            label = "NAME",
                            flex = 1,
                        },
                        {
                            key = "time",
                            label = "DATE",
                            width = 24,
                            align = "center",

                            format = function(value)
                                return os.date(
                                    "%d.%m.%Y %H:%M:%S",
                                    value
                                )
                            end,
                        },
                        {
                            key = "size",
                            label = "SIZE",
                            width = 14,
                            align = "center",

                            value = function(row)
                                return vim.fn.getfsize(row.path)
                            end,

                            format = function(value)
                                return string.format(
                                    "%.2f KiB",
                                    value / 1024
                                )
                            end,
                        },
                    },
                },
            }
        end,

        actions = {
            b = {
                target = "selected",
                handler = callbacks.history_baseline,
            },
            t = {
                target = "selected",
                handler = callbacks.history_candidate,
            },
            D = {
                target = "selected",
                handler = callbacks.history_delete,
            },
            r = {
                handler = function()
                    return true
                end,
            },
        },

        footer = function()
            return "b Baseline | t Target | D Delete"
                .. " | r Refresh | C Settings | q Close"
        end,
    }
end

return M
