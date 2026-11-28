local M = {}

local ns = vim.api.nvim_create_namespace("benchstat_view")

local metrics = {
	["sec/op"] = "EXECUTION TIME",
	["B/op"] = "MEMORY USAGE",
	["allocs/op"] = "ALLOCATIONS",
}

local function setup_highlights()
	local groups = {
		BenchstatTitle = "Title",
		BenchstatHeader = "Comment",
		BenchstatBorder = "FloatBorder",
		BenchstatImprovement = "DiagnosticOk",
		BenchstatRegression = "DiagnosticError",
		BenchstatNeutral = "Comment",
	}

	for name, link in pairs(groups) do
		vim.api.nvim_set_hl(0, name, {
			link = link,
		})
	end
end

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Benchstat",
	})
end

local function clean_value(value, metric)
	if not value then
		return "—"
	end

	if metric == "sec/op" then
		local units = {
			n = " ns",
			["µ"] = " µs",
			m = " ms",
		}

		for suffix, unit in pairs(units) do
			if value:sub(- #suffix) == suffix then
				return value:sub(1, - #suffix - 1) .. unit
			end
		end

		if tonumber(value) then
			return value .. " s"
		end
	elseif metric == "B/op" then
		if tonumber(value) == 0
			or value:match("^0%.?0*Ki$")
		then
			return "0 B"
		end

		local number, suffix =
			value:match("^([%d%.]+)([KMGT]i)$")

		if number then
			return number .. " " .. suffix .. "B"
		end

		if tonumber(value) then
			return value .. " B"
		end
	elseif metric == "allocs/op" then
		local number = tonumber(value)

		if number and number % 1 == 0 then
			return tostring(math.floor(number))
		end
	end

	return value
end

local function parse(output)
	local sections = {}
	local metadata = {}
	local current = nil

	for _, raw in ipairs(vim.split(output, "\n", {
		plain = true,
	})) do
		local line = vim.trim(raw)

		local key, value =
			line:match("^([%w_]+):%s*(.+)$")

		if key and value then
			metadata[key] = value
		end

		local metric = nil

		if line:find("vs base", 1, true) then
			for name in pairs(metrics) do
				if line:find(name, 1, true) then
					metric = name
					break
				end
			end
		end

		if metric then
			current = {
				metric = metric,
				title = metrics[metric],
				rows = {},
			}

			table.insert(sections, current)
		elseif current and line ~= ""
			and not line:find("|", 1, true)
		then
			-- Regular benchmark row:
			-- Append  2.919µ ± 1%  1.696µ ± 7%  -41.89%

			local name, before, after, tail =
				line:match(
					"^(%S+)%s+(%S+)%s+±%s+%S+"
					.. "%s+(%S+)%s+±%s+%S+%s*(.*)$"
				)

			-- Geometric mean has no confidence interval.
			if not name then
				name, before, after, tail =
					line:match(
						"^(geomean)%s+(%S+)%s+(%S+)%s*(.*)$"
					)
			end

			if name and before and after then
				local delta =
					tail:match("^([+-]%d+%.?%d*%%)")

				if not delta then
					if tail:match("^~") then
						delta = "~"
					elseif tail:match("^%?") then
						delta = "?"
					end
				end

				if delta then
					-- Hide undefined geometric means.
					if not (name == "geomean" and delta == "?") then
						table.insert(current.rows, {
							name = name == "geomean"
								and "Geomean" or name,

							before = clean_value(
								before, current.metric
							),

							after = clean_value(
								after, current.metric
							),

							delta = delta,
						})
					end
				end
			end
		end
	end

	return metadata, sections
end

local function display_width(text)
	return vim.fn.strdisplaywidth(text)
end

local function truncate(text, width)
	if display_width(text) <= width then
		return text
	end

	local result = ""

	for i = 0, vim.fn.strchars(text) - 1 do
		local char = vim.fn.strcharpart(text, i, 1)

		if display_width(result .. char) >= width then
			break
		end

		result = result .. char
	end

	return result .. "…"
end

local function align_left(text, width)
	text = truncate(text, width)

	return text .. string.rep(
		" ", math.max(0, width - display_width(text))
	)
end

local function align_right(text, width)
	text = truncate(text, width)

	return string.rep(
		" ", math.max(0, width - display_width(text))
	) .. text
end

local function delta_highlight(delta)
	local value = tonumber(
		(delta:gsub("%%", ""))
	)

	if not value or value == 0 then
		return "BenchstatNeutral"
	end

	if value < 0 then
		return "BenchstatImprovement"
	end

	return "BenchstatRegression"
end

local function render(win, baseline, candidate, metadata, sections)
	local buf = win.buf

	local padding = "  "
	local gap = "    "

	local width =
		vim.api.nvim_win_get_width(win.win) - 4

	local numeric_width =
		math.max(10, math.floor(width * 0.19))

	local name_width =
		width - numeric_width * 3 - #gap * 3

	-- Allow horizontal scrolling in very narrow windows.
	name_width = math.max(12, name_width)

	width =
		name_width + numeric_width * 3 + #gap * 3

	local lines = {}
	local highlights = {}

	local function add(text, group)
		local line = padding .. (text or "")

		table.insert(lines, line)

		if group then
			table.insert(highlights, {
				row = #lines - 1,
				start_col = #padding,
				end_col = #line,
				group = group,
			})
		end
	end

	local function separator()
		add(
			string.rep("─", width),
			"BenchstatBorder"
		)
	end

	local function row(name, before, after, delta)
		local prefix =
			align_left(name, name_width)
			.. gap
			.. align_right(before, numeric_width)
			.. gap
			.. align_right(after, numeric_width)
			.. gap

		local suffix =
			align_right(delta, numeric_width)

		return prefix .. suffix, #prefix
	end

	add()

	add("Baseline  : " .. baseline.name)
	add("Candidate : " .. candidate.name)

	add()

	add("Package   : " .. (metadata.pkg or "Unknown"))
	add("CPU       : " .. (metadata.cpu or "Unknown"))

	add(
		"Platform  : "
		.. (metadata.goos or "?")
		.. " / "
		.. (metadata.goarch or "?")
	)

	add()
	separator()

	for _, section in ipairs(sections) do
		if #section.rows > 0 then
			add()

			local title =
				section.title
				.. "  (" .. section.metric .. ")"

			add(title, "BenchstatTitle")

			separator()

			local header = row(
				"Benchmark",
				"Before",
				"After",
				"Delta"
			)

			add(header, "BenchstatHeader")

			separator()

			for _, item in ipairs(section.rows) do
				if item.name == "Geomean" then
					separator()
				end

				local text, delta_start = row(
					item.name,
					item.before,
					item.after,
					item.delta
				)

				add(text)

				table.insert(highlights, {
					row = #lines - 1,

					start_col =
						#padding + delta_start,

					end_col =
						#padding + #text,

					group =
						delta_highlight(item.delta),
				})
			end

			separator()
		end
	end

	add()

	local legend = {
		{
			text = "Negative: improvement",
			group = "BenchstatImprovement",
		},
		{
			text = "Positive: regression",
			group = "BenchstatRegression",
		},
		{
			text = "~: insignificant",
			group = "BenchstatNeutral",
		},
		{
			text = "?: undefined",
			group = "DiagnosticWarn",
		},
	}

	local legend_text = ""
	local legend_gap = "    "

	for i, item in ipairs(legend) do
		if i > 1 then
			legend_text = legend_text .. legend_gap
		end

		local start_col = #padding + #legend_text

		legend_text = legend_text .. item.text

		table.insert(highlights, {
			row = #lines,
			start_col = start_col,
			end_col = #padding + #legend_text,
			group = item.group,
		})
	end

	add(legend_text)

	add()
	add("r: Raw output    q: Close", "BenchstatHeader")
	add()

	vim.bo[buf].modifiable = true

	vim.api.nvim_buf_clear_namespace(
		buf, ns, 0, -1
	)

	vim.api.nvim_buf_set_lines(
		buf, 0, -1, false, lines
	)

	for _, hl in ipairs(highlights) do
		vim.api.nvim_buf_set_extmark(
			buf,
			ns,
			hl.row,
			hl.start_col,
			{
				end_col = hl.end_col,
				hl_group = hl.group,
			}
		)
	end

	vim.bo[buf].modifiable = false
end

local function show_raw(output)
	local win = Snacks.win({
		position = "float",
		width = 0.95,
		height = 0.9,
		border = "rounded",

		title = " Raw Benchstat Output ",
		title_pos = "center",

		wo = {
			number = false,
			relativenumber = false,
			wrap = false,
			signcolumn = "no",
			foldcolumn = "0",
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
end

local function open_window(baseline, candidate, output)
	setup_highlights()

	local metadata, sections = parse(output)

	local count = 0

	for _, section in ipairs(sections) do
		count = count + #section.rows
	end

	if count == 0 then
		notify(
			"Cannot parse benchmark results",
			vim.log.levels.WARN
		)

		show_raw(output)
		return
	end

	local win = Snacks.win({
		position = "float",

		width = 0.95,
		height = 0.9,

		border = "rounded",

		title = " Benchmark Comparison ",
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

	render(
		win,
		baseline,
		candidate,
		metadata,
		sections
	)

	vim.keymap.set("n", "r", function()
		show_raw(output)
	end, {
		buffer = win.buf,
		desc = "Show raw benchmark output",
	})

	vim.api.nvim_win_set_cursor(
		win.win, { 1, 0 }
	)
end

function M.open(baseline, candidate)
	if vim.fn.executable("benchstat") ~= 1 then
		notify(
			"benchstat not found",
			vim.log.levels.ERROR
		)

		return
	end

	vim.system({
		"benchstat",
		"Before=" .. baseline.path,
		"After=" .. candidate.path,
	}, {
		text = true,
	}, function(result)
		vim.schedule(function()
			if result.code ~= 0 then
				notify(
					result.stderr or "Comparison failed",
					vim.log.levels.ERROR
				)

				return
			end

			open_window(
				baseline,
				candidate,
				result.stdout or ""
			)
		end)
	end)
end

return M
