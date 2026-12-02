local M = {}
local last_profile = nil

local ns = vim.api.nvim_create_namespace("pprof_source")

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Pprof Source",
	})
end

local function setup_highlights()
	local groups = {
		PprofSourceTitle = "Title",
		PprofSourceHeader = "Comment",
		PprofSourceBorder = "FloatBorder",
		PprofSourceLine = "LineNr",
		PprofSourceLow = "DiagnosticOk",
		PprofSourceMedium = "DiagnosticWarn",
		PprofSourceHigh = "DiagnosticError",
	}

	for name, link in pairs(groups) do
		vim.api.nvim_set_hl(0, name, {
			link = link,
		})
	end

	vim.api.nvim_set_hl(0, "PprofHeatLow", {
		bg = "#20332e",
	})

	vim.api.nvim_set_hl(0, "PprofHeatMedium", {
		bg = "#3b3326",
	})

	vim.api.nvim_set_hl(0, "PprofHeatHigh", {
		bg = "#402631",
	})
end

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
	local win = Snacks.win({
		position = "float",
		width = 0.95,
		height = 0.9,
		border = "rounded",
		title = " Raw Source Profile ",
		title_pos = "center",
		wo = {
			number = false,
			relativenumber = false,
			wrap = false,
			signcolumn = "no",
		},
	})

	vim.bo[win.buf].modifiable = true

	vim.api.nvim_buf_set_lines(
		win.buf,
		0,
		-1,
		false,
		vim.split(output, "\n", {
			plain = true,
		})
	)

	vim.bo[win.buf].modifiable = false

	vim.keymap.set("n", "q", function()
		win:close()

		if vim.api.nvim_win_is_valid(parent) then
			vim.api.nvim_set_current_win(parent)
		end
	end, {
		buffer = win.buf,
		desc = "Back to source profile",
	})
end

-- Rendering

local function highlight_source(buf, ranges)
	if #ranges == 0 then
		return
	end

	local source = {}

	for i, range in ipairs(ranges) do
		source[i] = range.source
	end

	local ok, parser = pcall(
		vim.treesitter.get_string_parser,
		table.concat(source, "\n"),
		"go"
	)

	if not ok then
		return
	end

	local query = vim.treesitter.query.get(
		"go",
		"highlights"
	)

	if not query then
		return
	end

	local trees = parser:parse()

	if not trees or not trees[1] then
		return
	end

	local root = trees[1]:root()

	for id, node in query:iter_captures(
		root,
		table.concat(source, "\n"),
		0,
		-1
	) do
		local sr, sc, er, ec = node:range()

		local group = "@"
			.. query.captures[id]
			.. ".go"

		for i = sr, math.min(er, #ranges - 1) do
			local range = ranges[i + 1]

			local start_col = i == sr and sc or 0
			local end_col = i == er
				and ec
				or #range.source

			if end_col > start_col then
				vim.api.nvim_buf_set_extmark(
					buf,
					ns,
					range.row,
					range.start_col + start_col,
					{
						end_col = range.start_col
							+ end_col,
						hl_group = group,
						priority = 110,
					}
				)
			end
		end
	end
end

local function render(win, context, item, routines)
	local lines = {}
	local highlights = {}
	local line_map = {}
	local heatmap = {}
	local source_ranges = {}

	local padding = "  "
	local width = vim.api.nvim_win_get_width(win.win) - 4

	local function highlight(row, start_col, end_col, group)
		table.insert(highlights, {
			row = row,
			start_col = start_col,
			end_col = end_col,
			group = group,
		})
	end

	local function add(text, group)
		local line = padding .. (text or "")

		table.insert(lines, line)

		if group then
			highlight(
				#lines - 1,
				#padding,
				#line,
				group
			)
		end
	end

	local function separator()
		add(
			string.rep("─", math.max(1, width)),
			"PprofSourceBorder"
		)
	end

	add()
	add("Function  : " .. item.name)
	add("Benchmark : " .. context.benchmark)
	add("Metric    : " .. context.kind.sample)
	add("Self      : " .. item.flat)
	add("Total     : " .. item.cumulative)
	add()
	separator()

	for _, routine in ipairs(routines) do
		add()
		add(routine.name, "PprofSourceTitle")
		add(routine.file, "PprofSourceHeader")
		add()
		separator()

		add(
			string.format(
				"%12s  %12s  %6s  %s",
				"Self",
				"Total",
				"Line",
				"Source"
			),
			"PprofSourceHeader"
		)

		separator()

		local total = parse_value(
			routine.cumulative or item.cumulative
		)

		for _, row in ipairs(routine.rows) do
			local flat = string.format(
				"%12s",
				row.flat
			)

			local cumulative = string.format(
				"%12s",
				row.cumulative
			)

			local number = string.format(
				"%6d",
				row.number
			)

			local text = flat
				.. "  "
				.. cumulative
				.. "  "
				.. number
				.. "  "
				.. row.source

			add(text)

			local heat = heat_highlight(
				row.cumulative,
				total
			)

			if heat then
				table.insert(heatmap, {
					row = #lines - 1,
					group = heat,
				})
			end

			table.insert(source_ranges, {
				row = #lines - 1,
				start_col = #padding
					+ #flat
					+ #cumulative
					+ #number
					+ 6,
				end_col = #lines[#lines],
				source = row.source,
			})

			local start = #padding
			highlight(
				#lines - 1,
				start,
				start + #flat,
				value_highlight(row.flat, total)
			)

			start = start + #flat + 2

			highlight(
				#lines - 1,
				start,
				start + #cumulative,
				value_highlight(row.cumulative, total)
			)

			start = start + #cumulative + 2

			highlight(
				#lines - 1,
				start,
				start + #number,
				"PprofSourceLine"
			)

			line_map[#lines] = {
				file = routine.file,
				number = row.number,
			}
		end

		separator()
	end

	add()
	add("COLOR DESCRIPTION", "PprofSourceTitle")
	add()
	add("Low: <10%", "PprofSourceLow")
	add("Medium: 10-30%", "PprofSourceMedium")
	add("High: >=30%", "PprofSourceHigh")
	add()
	add(
		"Percentages are relative to the routine's total.",
		"PprofSourceHeader"
	)
	add()
	separator()
	add()
	add(
		"Enter: Go to source    "
		.. "r: Raw output    "
		.. "q: Back",
		"PprofSourceHeader"
	)
	add()

	vim.bo[win.buf].modifiable = true

	vim.api.nvim_buf_clear_namespace(
		win.buf, ns, 0, -1
	)

	vim.api.nvim_buf_set_lines(
		win.buf, 0, -1, false, lines
	)

	for _, hl in ipairs(highlights) do
		vim.api.nvim_buf_set_extmark(
			win.buf,
			ns,
			hl.row,
			hl.start_col,
			{
				end_col = hl.end_col,
				hl_group = hl.group,
			}
		)
	end

	for _, item in ipairs(heatmap) do
		vim.api.nvim_buf_set_extmark(
			win.buf,
			ns,
			item.row,
			0,
			{
				end_row = item.row + 1,
				end_col = 0,
				hl_group = item.group,
				hl_eol = true,
				hl_mode = "combine",
				priority = 200,
			}
		)
	end

	vim.bo[win.buf].modifiable = false

	return line_map, source_ranges
end

-- Window
local function jump_to_source(location, context)
	local file = location.file

	if vim.fn.filereadable(file) ~= 1 then
		file = vim.fs.joinpath(
			context.cwd,
			file
		)
	end

	if vim.fn.filereadable(file) ~= 1 then
		notify(
			"Source file not found:\n" .. file,
			vim.log.levels.ERROR
		)

		return
	end

	local target = nil

	for _, winid in ipairs(
		vim.api.nvim_tabpage_list_wins(0)
	) do
		local config =
			vim.api.nvim_win_get_config(winid)

		local buf =
			vim.api.nvim_win_get_buf(winid)

		if config.relative == ""
			and vim.bo[buf].buftype == ""
			and vim.bo[buf].filetype == "go"
		then
			target = winid
			break
		end
	end

	if not target then
		notify(
			"Editor window not found",
			vim.log.levels.WARN
		)

		return
	end

	vim.api.nvim_set_current_win(target)

	vim.cmd.edit(vim.fn.fnameescape(file))

	local count = vim.api.nvim_buf_line_count(0)

	vim.api.nvim_win_set_cursor(target, {
		math.min(location.number, count),
		0,
	})

	vim.cmd("normal! zz")
	return target
end

local function show(context, item, output, parent)
	setup_highlights()

	local routines = parse(output)

	if #routines == 0 then
		notify(
			"Cannot parse function source",
			vim.log.levels.WARN
		)

		show_raw(output, parent)
		return
	end

	local win = Snacks.win({
		position = "float",
		width = 0.95,
		height = 0.9,
		border = "rounded",
		title = " Source Profile ",
		title_pos = "center",
		wo = {
			number = false,
			relativenumber = false,
			wrap = false,
			cursorline = false,
			signcolumn = "no",
			foldcolumn = "0",
			sidescrolloff = 0,
		},
	})

	local line_map, source_ranges = render(win, context, item, routines)
	highlight_source(win.buf, source_ranges)

	vim.keymap.set("n", "<CR>", function()
		local cursor = vim.api.nvim_win_get_cursor(
			win.win
		)

		local location = line_map[cursor[1]]

		if not location then
			return
		end

		local target = jump_to_source(
			location,
			context
		)

		if not target then
			return
		end

		last_profile = {
			context = vim.deepcopy(context),
			item = vim.deepcopy(item),
			output = output,
			cursor = cursor,
		}

		-- Close source profile
		win:close()

		-- Close main profile
		if vim.api.nvim_win_is_valid(parent) then
			vim.api.nvim_win_close(parent, true)
		end

		-- Restore editor focus
		if vim.api.nvim_win_is_valid(target) then
			vim.api.nvim_set_current_win(target)
		end
	end, {
		buffer = win.buf,
		desc = "Jump to source line",
	})

	vim.keymap.set("n", "r", function()
		show_raw(output, win.win)
	end, {
		buffer = win.buf,
		desc = "Show raw source output",
	})

	vim.keymap.set("n", "q", function()
		win:close()

		if vim.api.nvim_win_is_valid(parent) then
			vim.api.nvim_set_current_win(parent)
		end
	end, {
		buffer = win.buf,
		desc = "Back to profile",
	})

	vim.api.nvim_set_current_win(win.win)

	vim.api.nvim_win_set_cursor(
		win.win, { 1, 0 }
	)
end


function M.load(context, item, callback)
    local name = item.name:gsub(
        "%s+%(inline%)$", ""
    )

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

    return vim.system(args, {
        cwd = context.cwd,
        text = true,
    }, function(result)
        vim.schedule(function()
            if result.code ~= 0 then
                callback(nil, result.stderr)
                return
            end

            local output = result.stdout or ""

            callback({
                item = item,
                routines = parse(output),
                output = output,
            })
        end)
    end)
end

M.parse_value = parse_value
M.jump = jump_to_source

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

	vim.system(args, {
		cwd = context.cwd,
		text = true,
	}, function(result)
		vim.schedule(function()
			if result.code ~= 0 then
				notify(
					"Source analysis failed:\n"
					.. (result.stderr or ""),
					vim.log.levels.ERROR
				)

				return
			end

			if not vim.api.nvim_win_is_valid(parent) then
				return
			end

			show(
				context,
				item,
				result.stdout or "",
				parent
			)
		end)
	end)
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

    show(
        saved.context,
        saved.item,
        saved.output,
        nil
    )

    vim.api.nvim_win_set_cursor(
        0,
        saved.cursor
    )
end

return M
