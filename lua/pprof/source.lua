local M = {}
local last_profile = nil


local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Pprof Source",
	})
end

local highlights = {
    PprofSourceTitle = { link = "Title" }, PprofSourceHeader = { link = "Comment" },
    PprofSourceBorder = { link = "FloatBorder" }, PprofSourceLine = { link = "LineNr" },
    PprofSourceLow = { link = "DiagnosticOk" }, PprofSourceMedium = { link = "DiagnosticWarn" }, PprofSourceHigh = { link = "DiagnosticError" },
    PprofHeatLow = { bg = "#20332e" }, PprofHeatMedium = { bg = "#3b3326" }, PprofHeatHigh = { bg = "#402631" },
}

-- Parsing

local function parse(output)
	local routines = {}
	local current = nil

	for _, line in ipairs(vim.split(output, "\n", {
		plain = true,
	})) do
		local name, file = line:match(
			"^ROUTINE%s+========================%s+"
			.. "(.-)%s+in%s+(.+)$"
		)

		if name then
			current = {
				name = name,
				file = vim.trim(file),
				rows = {},
			}

			table.insert(routines, current)
		elseif current then
			local flat, cumulative, number, source =
				line:match(
					"^%s*(%S+)%s+"
					.. "(%S+)%s+"
					.. "(%d+): ?(.*)$"
				)

			if number then
				table.insert(current.rows, {
					flat = flat,
					cumulative = cumulative,
					number = tonumber(number),
					source = source,
				})
			else
				local self, total = line:match(
					"^%s*(%S+)%s+(%S+)%s+of"
				)

				if self then
					current.flat = self
					current.cumulative = total
				end
			end
		end
	end

	return routines
end

-- Values

local units = {
	ns = 1e-9,
	us = 1e-6,
	["µs"] = 1e-6,
	["μs"] = 1e-6,
	ms = 1e-3,
	s = 1,
	min = 60,
	hrs = 3600,

	B = 1,
	kB = 1024,
	KB = 1024,
	MB = 1024 ^ 2,
	GB = 1024 ^ 3,
	TB = 1024 ^ 4,

	k = 1e3,
	M = 1e6,
	G = 1e9,
	T = 1e12,
}

local function parse_value(value)
	if not value or value == "." then
		return 0
	end

	local number, unit = value:match(
		"^([%d%.]+)(.*)$"
	)

	number = tonumber(number)

	if not number then
		return 0
	end

	if unit == "" then
		return number
	end

	if not units[unit] then
		return 0
	end

	return number * units[unit]
end

local function value_highlight(value, total)
	local number = parse_value(value)

	if number == 0 or total <= 0 then
		return "PprofSourceHeader"
	end

	local percent = number / total * 100

	if percent >= 30 then
		return "PprofSourceHigh"
	end

	if percent >= 10 then
		return "PprofSourceMedium"
	end

	return "PprofSourceLow"
end

-- Raw output
local function heat_highlight(value, total)
	local number = parse_value(value)

	if number <= 0 or total <= 0 then
		return nil
	end

	local percent = number / total * 100

	if percent >= 30 then
		return "PprofHeatHigh"
	end

	if percent >= 10 then
		return "PprofHeatMedium"
	end

	return "PprofHeatLow"
end

local function show_raw(output, parent)
    return require("core.ui").raw({
        title = " Raw Source Profile ",  width = 0.95,
        lines = vim.split(output, "\n", { plain = true }),
        return_to = parent,
    })
end
-- Rendering

local function show(context, item, output, parent, cursor)
    local routines = parse(output)
    if #routines == 0 then notify("Cannot parse function source", vim.log.levels.WARN); return show_raw(output, parent) end
    local function total(group) return parse_value(group.cumulative or item.cumulative) end
    return require("core.ui").report({
        title = " Source Profile ", filetype = "go-pprof-source", width = 0.95, highlights = highlights, initial_cursor = cursor, return_to = parent,
        components = {
            { type = "lines", padding = "  ", items = { "", "Function  : " .. item.name, "Benchmark : " .. context.benchmark,
                "Metric    : " .. context.kind.sample, "Self      : " .. item.flat, "Total     : " .. item.cumulative, "" } },
            { type = "text", text = function(_, screen) return "  " .. string.rep("─", math.max(1, screen.window:size().width - 4)) end, highlight = "PprofSourceBorder" },
            { type = "source", items = routines, language = "go", border = "PprofSourceBorder",
                title_color = "PprofSourceTitle", subtitle_color = "PprofSourceHeader",
                columns = {
                    { key = "flat", label = "Self", width = 12, color = function(value, _, group) return value_highlight(value, total(group)) end },
                    { key = "cumulative", label = "Total", width = 12, color = function(value, _, group) return value_highlight(value, total(group)) end },
                    { key = "number", label = "Line", width = 6, color = "PprofSourceLine" },
                    { key = "source", label = "Source", syntax = true },
                },
                heat = function(row, group) return heat_highlight(row.cumulative, total(group)) end,
                source = function(location)
                    local root
                    if vim.fn.filereadable(location.file) ~= 1 then root = context.cwd end
                    return { path = location.file, root = root,
                        row = location.number, editor = "go", reveal = false, close_windows = { parent },
                        error = "Source file not found:\n" .. location.file,
                        on_open = function(cursor) last_profile = { context = vim.deepcopy(context), item = vim.deepcopy(item), output = output, cursor = cursor } end }
                end,
            },
            { type = "lines", padding = "  ", items = { "", "COLOR DESCRIPTION", "" }, highlight = "PprofSourceTitle" },
            { type = "text", text = "  Low: <10%", highlight = "PprofSourceLow" },
            { type = "text", text = "  Medium: 10-30%", highlight = "PprofSourceMedium" },
            { type = "text", text = "  High: >=30%", highlight = "PprofSourceHigh" },
            { type = "lines", padding = "  ", items = { "", "Percentages are relative to the routine's total.", "" }, highlight = "PprofSourceHeader" },
            { type = "text", text = function(_, screen) return "  " .. string.rep("─", math.max(1, screen.window:size().width - 4)) end, highlight = "PprofSourceBorder" },
            { type = "lines", padding = "  ", items = { "", "Enter: Go to source    r: Raw output    q: Back", "" }, highlight = "PprofSourceHeader" },
        },
        commands = { r = { run = function(_, _, screen) show_raw(output, screen.window.win) end } },

    })
end

-- Public API

function M.open(context, item, parent)
	local name = item.name:gsub(
		"%s+%(inline%)$", ""
	)

	-- Quote regular expression characters.
	local pattern = name:gsub(
		"([\\%.%+%*%?%(%)%|%[%]%{%}%^%$])",
		"\\%1"
	)

	local args = {
		"go",
		"tool",
		"pprof",
		"-list=^" .. pattern .. "$",
		"-sample_index=" .. context.kind.sample,
		context.binary,
		context.profile,
	}

    return require("core.ui").process({
        command = args, cwd = context.cwd, parent = parent, title = "Pprof Source", error = "Source analysis failed:",
        complete = function(output) show(context, item, output, parent) end,
    })
end

function M.back()
    if not last_profile then
        notify(
            "No previous source profile",
            vim.log.levels.WARN
        )

        return
    end

    local saved = last_profile

    return show(saved.context, saved.item, saved.output, nil, saved.cursor)
end

return M
