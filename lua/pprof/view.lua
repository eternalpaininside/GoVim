local M = {}

local ns = vim.api.nvim_create_namespace("pprof_view")

local function setup_highlights()
	local groups = {
		PprofTitle = "Title",
		PprofHeader = "Comment",
		PprofBorder = "FloatBorder",
		PprofLow = "DiagnosticOk",
		PprofMedium = "DiagnosticWarn",
		PprofHigh = "DiagnosticError",
	}

	for name, link in pairs(groups) do
		vim.api.nvim_set_hl(0, name, {
			link = link,
		})
	end
end

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Go Profiling",
	})
end

-- Parsing

local function parse(output)
	local metadata = {}
	local rows = {}

	for _, raw in ipairs(vim.split(output, "\n", {
		plain = true,
	})) do
		local line = vim.trim(raw)

		local key, value = line:match(
			"^([%w_]+):%s*(.+)$"
		)

		if key and value then
			metadata[key:lower()] = value
		end

		local duration, samples, usage = line:match(
			"^Duration:%s*(.-),%s*Total samples%s*=%s*"
			.. "(.-)%s*%((.-)%)"
		)

		if duration then
			metadata.duration = duration
			metadata.samples = samples
			metadata.usage = usage
		end

		local coverage = line:match(
			"^Showing nodes accounting for .-,%s*"
			.. "([%d%.]+%%)"
		)

		if coverage then
			metadata.coverage = coverage
		end

		local flat, flat_percent, sum_percent,
		cumulative, cumulative_percent, name =
			line:match(
				"^(%S+)%s+"
				.. "([%d%.]+%%)%s+"
				.. "([%d%.]+%%)%s+"
				.. "(%S+)%s+"
				.. "([%d%.]+%%)%s+"
				.. "(.+)$"
			)

		if name then
			table.insert(rows, {
				name = name,
				flat = flat,
				flat_percent = flat_percent,
				sum_percent = sum_percent,
				cumulative = cumulative,
				cumulative_percent = cumulative_percent,
			})
		end
	end

	metadata.total = output:match(
		"Showing nodes accounting for .-,%s*"
		.. "[%d%.]+%% of (%S+) total"
	) or output:match(
		"Total samples%s*=%s*(%S+)"
	)

	return metadata, rows
end

-- Text formatting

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
		" ",
		math.max(0, width - display_width(text))
	)
end

local function align_right(text, width)
	text = truncate(text, width)

	return string.rep(
		" ",
		math.max(0, width - display_width(text))
	) .. text
end

local function percentage_highlight(value)
	local number = tonumber((value:gsub("%%", "")))

	if not number then
		return "PprofHeader"
	end

	if number >= 30 then
		return "PprofHigh"
	end

	if number >= 10 then
		return "PprofMedium"
	end

	return "PprofLow"
end

-- Raw output

local function show_raw(output)
	local win = Snacks.win({
		position = "float",
		width = 0.95,
		height = 0.9,
		border = "rounded",
		title = " Raw Pprof Output ",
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

-- Rendering

local function prepare_rows(rows, state)
	local result = {}

	for _, item in ipairs(rows) do
		local is_runtime = item.name:match("^runtime%.")
			or item.name:match("^runtime/")

		if not state.hide_runtime or not is_runtime then
			table.insert(result, item)
		end
	end

	local field = state.sort == "self"
		and "flat_percent"
		or "cumulative_percent"

	table.sort(result, function(a, b)
		local av = tonumber(
			(a[field]:gsub("%%", ""))
		) or 0

		local bv = tonumber(
			(b[field]:gsub("%%", ""))
		) or 0

		if av == bv then
			return a.name < b.name
		end

		return av > bv
	end)

	return result
end

local function render(
	win,
	benchmark,
	metadata,
	rows,
	context,
	state
)
	local total_rows = #rows
	rows = prepare_rows(rows, state)

	state.line_map = {}

	local buf = win.buf

	local padding = "  "
	local gap = "    "

	local width = vim.api.nvim_win_get_width(win.win) - 4

	local numeric_width = math.max(
		9,
		math.floor(width * 0.12)
	)

	local name_width = math.max(
		12,
		width - numeric_width * 4 - #gap * 4
	)

	width = name_width
		+ numeric_width * 4
		+ #gap * 4

	local lines = {}
	local highlights = {}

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
			string.rep("─", width),
			"PprofBorder"
		)
	end

	local function row(columns, groups)
		local text = ""
		local spans = {}

		for i, value in ipairs(columns) do
			if i > 1 then
				text = text .. gap
			end

			local start_col = #padding + #text

			if i == 1 then
				text = text .. align_left(
					value,
					name_width
				)
			else
				text = text .. align_right(
					value,
					numeric_width
				)
			end

			if groups and groups[i] then
				table.insert(spans, {
					start_col = start_col,
					end_col = #padding + #text,
					group = groups[i],
				})
			end
		end

		add(text)

		for _, span in ipairs(spans) do
			highlight(
				#lines - 1,
				span.start_col,
				span.end_col,
				span.group
			)
		end
	end

	-- Metadata

	local kind = context.kind

	add()

	add("Benchmark : " .. benchmark)
	add("Profile   : " .. kind.name)
	add("Metric    : " .. kind.sample)

	if kind.sample == "cpu" then
		add("Duration  : " .. (metadata.duration or "Unknown"))
		add("Samples   : " .. (metadata.samples or "Unknown"))
		add("CPU Usage : " .. (metadata.usage or "Unknown"))
	else
		add("Total     : " .. (metadata.total or "Unknown"))
	end

	add("Coverage  : " .. (metadata.coverage or "Unknown"))
	add("Time      : " .. (metadata.time or "Unknown"))
	add(
		"Sort      : "
		.. (state.sort == "self" and "Self" or "Total")
	)

	add(
		"Runtime   : "
		.. (state.hide_runtime and "Hidden" or "Visible")
	)

	add(
		"Functions : "
		.. #rows
		.. " / "
		.. total_rows
	)

	add()
	separator()

	-- Table

	add()
	add("HOT FUNCTIONS", "PprofTitle")

	separator()

	row({
		"Function",
		"Self",
		state.sort == "self" and "Self % ↓" or "Self %",
		"Total",
		state.sort == "total" and "Total % ↓" or "Total %",
	}, {
		"PprofHeader",
		"PprofHeader",
		"PprofHeader",
		"PprofHeader",
		"PprofHeader",
	})

	separator()

	if #rows == 0 then
		add(
			"No functions match the current filter",
			"PprofHeader"
		)
	end

	for _, item in ipairs(rows) do
		row({
			item.name,
			item.flat,
			item.flat_percent,
			item.cumulative,
			item.cumulative_percent,
		}, {
			[3] = percentage_highlight(
				item.flat_percent
			),
			[5] = percentage_highlight(
				item.cumulative_percent
			),
		})

		state.line_map[#lines] = item
	end

	separator()
	add()

	-- Colored legend

	local legend = {
		{
			text = "Low: <10%",
			group = "PprofLow",
		},
		{
			text = "Medium: 10-30%",
			group = "PprofMedium",
		},
		{
			text = "High: >=30%",
			group = "PprofHigh",
		},
	}

	local legend_text = ""

	for i, item in ipairs(legend) do
		if i > 1 then
			legend_text = legend_text .. gap
		end

		local start_col = #padding + #legend_text

		legend_text = legend_text .. item.text

		highlight(
			#lines,
			start_col,
			#padding + #legend_text,
			item.group
		)
	end

	add(legend_text)

	add()
	separator()
	add()
	add("COLUMN DESCRIPTION", "PprofTitle")
	add()

	local metric_descriptions = {
		cpu = "CPU time",
		inuse_space = "Retained memory",
		inuse_objects = "Live object count",
		alloc_space = "Allocated memory",
		alloc_objects = "Allocation count",
		delay = "Synchronization delay",
		contentions = "Contention event count",
	}

	local metric = metric_descriptions[kind.sample]
		or "Resource usage"

	local descriptions = {
		{
			name = "Function",
			text = "Function name",
		},
		{
			name = "Self",
			text = metric .. " attributed directly to the function",
		},
		{
			name = "Self %",
			text = "Direct share of the total profile value",
		},
		{
			name = "Total",
			text = metric .. " including called functions",
		},
		{
			name = "Total %",
			text = "Cumulative share of the total profile value",
		},
	}

	for _, item in ipairs(descriptions) do
		local name = align_left(item.name, 10)

		add(name .. " : " .. item.text)

		highlight(
			#lines - 1,
			#padding,
			#padding + #item.name,
			"PprofTitle"
		)
	end

	add()
	separator()
	add()
	local actions = {
		"Enter: Source",
		"s: Sort",
		"f: Toggle Runtime",
	}

	if require("pprof_metrics").available(context) then
		table.insert(actions, "m: Switch metric")
	end

	table.insert(actions, "r: Raw output")
	table.insert(actions, "q: Close")

	add(
		table.concat(actions, "    "),
		"PprofHeader"
	)
	add()

	-- Buffer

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

-- Public API

function M.open(benchmark, output, context)
	setup_highlights()

	local metadata, rows = parse(output)

	if #rows == 0 then
		notify(
			"Cannot parse profiling results",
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
		title = " " .. context.kind.name .. " Profile ",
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

	local state = {
		sort = "self",
		hide_runtime = false,
	}

	local function refresh()
		if not vim.api.nvim_win_is_valid(win.win) then
			return
		end

		vim.api.nvim_win_set_config(win.win, {
			title = " " .. context.kind.name .. " Profile ",
			title_pos = "center",
		})

		local cursor = vim.api.nvim_win_get_cursor(win.win)

		render(
			win,
			benchmark,
			metadata,
			rows,
			context,
			state
		)

		local line_count = vim.api.nvim_buf_line_count(win.buf)

		vim.api.nvim_win_set_cursor(win.win, {
			math.min(cursor[1], line_count),
			0,
		})
	end

	vim.keymap.set("n", "s", function()
		if state.sort == "self" then
			state.sort = "total"
		else
			state.sort = "self"
		end

		refresh()
	end, {
		buffer = win.buf,
		desc = "Toggle profile sorting",
	})

	vim.keymap.set("n", "f", function()
		state.hide_runtime = not state.hide_runtime

		refresh()
	end, {
		buffer = win.buf,
		desc = "Toggle runtime functions",
	})

	local switching = false

	vim.keymap.set("n", "m", function()
		if switching then
			return
		end

		require("pprof_metrics").select(
			context,
			function(updated)
				switching = true

				require("pprof").analyze(
					updated,
					function(new_output, new_context)
						switching = false

						if not vim.api.nvim_win_is_valid(win.win) then
							return
						end

						local new_metadata, new_rows =
							parse(new_output)

						output = new_output
						context = new_context
						metadata = new_metadata
						rows = new_rows

						refresh()

						if vim.api.nvim_win_is_valid(win.win) then
							vim.api.nvim_set_current_win(win.win)
						end
					end
				)
			end
		)
	end, {
		buffer = win.buf,
		desc = "Switch profile metric",
	})

	vim.keymap.set("n", "<CR>", function()
		local cursor = vim.api.nvim_win_get_cursor(win.win)

		local item = state.line_map
			and state.line_map[cursor[1]]

		if not item then
			return
		end

		require("pprof_source").open(
			context,
			item,
			win.win
		)
	end, {
		buffer = win.buf,
		desc = "Open function source profile",
	})

	refresh()

	vim.keymap.set("n", "r", function()
		show_raw(output)
	end, {
		buffer = win.buf,
		desc = "Show raw profiling output",
	})

	vim.api.nvim_win_set_cursor(
		win.win,
		{ 1, 0 }
	)
end

return M
