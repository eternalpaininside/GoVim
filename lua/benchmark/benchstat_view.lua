local M = {}
local ui = require("core.ui")
local parser = require("benchmark.benchstat_parser")

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Benchstat",
	})
end

local function show_raw(output)
    return ui.raw({ title = " Raw Benchstat Output ", width = 0.95,
        lines = vim.split(output, "\n", { plain = true }) })
end

local function delta_color(delta)
    local value = tonumber((delta:gsub("%%", "")))
    return (not value or value == 0) and "muted" or value < 0 and "green" or "red"
end

local function open_window(baseline, candidate, output)
    local metadata, sections = parser.parse(output)
    local count = 0
    for _, section in ipairs(sections) do count = count + #section.rows end
    if count == 0 then
        notify("Cannot parse benchmark results", vim.log.levels.WARN)
        return show_raw(output)
    end
    local components = {
        { type = "lines", padding = "  ", items = {
            "", "Baseline  : " .. baseline.name, "Candidate : " .. candidate.name, "",
            "Package   : " .. (metadata.pkg or "Unknown"), "CPU       : " .. (metadata.cpu or "Unknown"),
            "Platform  : " .. (metadata.goos or "?") .. " / " .. (metadata.goarch or "?"),
        } },
    }
    for index, section in ipairs(sections) do
        components[#components + 1] = {
            type = "table", id = "metric-" .. index, title = section.title, controls = false,
            rows = section.rows, row_id = "name",
            columns = {
                { key = "name", label = "Benchmark", flex = 1 },
                { key = "before", label = "Before", width = 18, align = "right" },
                { key = "after", label = "After", width = 18, align = "right" },
                { key = "delta", label = "Change", width = 18, align = "right", color = delta_color },
            },
        }
    end
    components[#components + 1] = { type = "segments", items = {
        { "  Negative: improvement    ", "green" }, { "Positive: regression    ", "red" },
        { "~: insignificant    ", "muted" }, { "?: undefined", "yellow" },
    } }
    return ui.report({ title = " Benchmark Comparison ", filetype = "go-benchstat", width = 0.95,
        components = components, footer = "r Raw output · q Close", commands = { r = { run = function() show_raw(output) end } } })
end

function M.open(baseline, candidate)
    return ui.process({
        executable = "benchstat", title = "Benchstat", error = "Comparison failed",
        command = { "benchstat", "Before=" .. baseline.path, "After=" .. candidate.path },
        complete = function(output) open_window(baseline, candidate, output) end,
    })
end

return M
