local model = require("pprof.parser")
local prepare_rows = model.prepare_rows

local M = {}
local ui = require("core.ui")
local parser = require("pprof.parser")

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Go Profiling",
	})
end

local function percentage_color(value)
    local number = tonumber((value:gsub("%%", "")))
    return not number and "muted" or number >= 30 and "red" or number >= 10 and "yellow" or "green"
end

function M.open(benchmark, output, context)
    local metadata, rows = parser.parse(output)
    local function raw()
        return ui.raw({ title = " Raw Pprof Output ", width = 0.95,
            lines = vim.split(output, "\n", { plain = true }) })
    end
    if #rows == 0 then
        notify("Cannot parse profiling results", vim.log.levels.WARN)
        return raw()
    end
    local state = { sort = "self", hide_runtime = false }
    return ui.report({
        title = function() return " " .. context.kind.name .. " Profile " end, filetype = "go-pprof", width = 0.95,
        state = state, state_reference = true,
        components = {
            { type = "lines", padding = "  ", items = function()
                local kind = context.kind
                local lines = { "", "Benchmark : " .. benchmark, "Profile   : " .. kind.name, "Metric    : " .. kind.sample }
                if kind.sample == "cpu" then
                    vim.list_extend(lines, { "Duration  : " .. (metadata.duration or "Unknown"),
                        "Samples   : " .. (metadata.samples or "Unknown"), "CPU Usage : " .. (metadata.usage or "Unknown") })
                else lines[#lines + 1] = "Total     : " .. (metadata.total or "Unknown") end
                vim.list_extend(lines, { "Coverage  : " .. (metadata.coverage or "Unknown"),
                    "Time      : " .. (metadata.time or "Unknown"), "Sort      : " .. (state.sort == "self" and "Self" or "Total"),
                    "Runtime   : " .. (state.hide_runtime and "Hidden" or "Visible"),
                    "Functions : " .. #prepare_rows(rows, state) .. " / " .. #rows })
                return lines
            end },
            { type = "table", id = "functions", title = "HOT FUNCTIONS", controls = false,
                row_id = "name", rows = function() return prepare_rows(rows, state) end,
                columns = function() return {
                    { key = "name", label = "Function", flex = 1 },
                    { key = "flat", label = "Self", width = 12, align = "right" },
                    { key = "flat_percent", label = state.sort == "self" and "Self % ↓" or "Self %", width = 12, align = "right", color = percentage_color },
                    { key = "cumulative", label = "Total", width = 12, align = "right" },
                    { key = "cumulative_percent", label = state.sort == "total" and "Total % ↓" or "Total %", width = 12, align = "right", color = percentage_color },
                } end,
                on_select = function(item, current) require("pprof.source").open(context, item, current.window.win) end },
            { type = "segments", items = { { "  Low: <10%    ", "green" }, { "Medium: 10-30%    ", "yellow" }, { "High: >=30%", "red" } } },
            { type = "heading", text = "COLUMN DESCRIPTION" },
            { type = "lines", padding = "  ", items = function()
                local descriptions = { cpu = "CPU time", inuse_space = "Retained memory", inuse_objects = "Live object count",
                    alloc_space = "Allocated memory", alloc_objects = "Allocation count", delay = "Synchronization delay", contentions = "Contention event count" }
                local metric = descriptions[context.kind.sample] or "Resource usage"
                return { "Function   : Function name", "Self       : " .. metric .. " attributed directly to the function",
                    "Self %     : Direct share of the total profile value", "Total      : " .. metric .. " including called functions",
                    "Total %    : Cumulative share of the total profile value" }
            end },
        },
        footer = function()
            return "Enter Source · s Sort · f Toggle Runtime · "
                .. (require("pprof.metrics").available(context) and "m Switch metric · " or "") .. "r Raw output · q Close"
        end,
        commands = {
            s = { field = "sort", cycle = { "self", "total" } },
            f = { field = "hide_runtime", toggle = true },
            r = { run = raw },
            m = {
                pick = function(_, selected) require("pprof.metrics").select(context, selected) end,
                load = function(_, done, _, updated)
                    require("pprof").analyze(updated, function(new_output, new_context)
                        if new_output == nil then done(); return end
                        local new_metadata, new_rows = parser.parse(new_output)
                        done({ output = new_output, context = new_context, metadata = new_metadata, rows = new_rows })
                    end)
                end,
                target = "profile", focus = true,
                loaded = function(data) output, context, metadata, rows = data.output, data.context, data.metadata, data.rows end,
            },
        },
    })
end

return M
