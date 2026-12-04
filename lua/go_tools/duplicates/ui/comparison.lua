local M = {}

local ui = require("go_tools.duplicates.ui.format")

local api = vim.api

local function notify(message, level)
	vim.notify(
		tostring(message),
		level or vim.log.levels.INFO,
		{
			title = "Duplicate Comparison",
		}
	)
end

local function read_fragment(root, occurrence)
	local path = occurrence.path
		or vim.fs.joinpath(
			root,
			occurrence.relative_path
		)

	local ok, lines = pcall(
		vim.fn.readfile,
		path
	)

	if not ok then
		return nil, "Cannot read file: " .. path
	end

	local first, last =
		ui.occurrence_lines(occurrence)

	if first < 1
		or last < first
		or last > #lines then
		return nil,
			"Source has changed. Refresh analysis."
	end

	local fragment = {}

	for index = first, last do
		table.insert(fragment, lines[index])
	end

	return {
		path = path,

		relative_path =
			occurrence.relative_path or path,

		first = first,
		last = last,

		lines = fragment,
		occurrence = occurrence,
	}
end

local function create_buffer(fragment)
	local buffer = api.nvim_create_buf(
		false,
		true
	)

	vim.bo[buffer].buftype = "nofile"
	vim.bo[buffer].bufhidden = "wipe"
	vim.bo[buffer].swapfile = false
	vim.bo[buffer].modifiable = true

	api.nvim_buf_set_lines(
		buffer,
		0,
		-1,
		false,
		fragment.lines
	)

	vim.bo[buffer].filetype = "go"
	vim.bo[buffer].modified = false
	vim.bo[buffer].modifiable = false

	return buffer
end

local function configure_window(
	window,
	buffer,
	fragment,
	side
)
	api.nvim_win_set_buf(window, buffer)

	local options = vim.wo[window]

	options.number = true
	options.relativenumber = false

	options.wrap = false
	options.cursorline = true

	options.signcolumn = "no"
	options.foldcolumn = "0"
	options.foldenable = false

	options.list = false
	options.numberwidth = 6

	options.statuscolumn = string.format(
		"%%{v:virtnum == 0 ? v:lnum + %d : ''}%%= ",
		fragment.first - 1
	)

	api.nvim_win_set_config(window, {
		title = ui.fit(
			string.format(
				"%s: %s [%d-%d]",
				side,
				fragment.relative_path,
				fragment.first,
				fragment.last
			),
			api.nvim_win_get_width(window) - 2
		),

		title_pos = "center",
	})
	pcall(
		vim.treesitter.start,
		buffer,
		"go"
	)
end

local function occurrence_label(occurrence)
	return string.format(
		"%s · %s tokens",
		ui.location(occurrence),
		ui.number(occurrence.token_count)
	)
end

local function choose_occurrence(
	group,
	excluded,
	prompt,
	complete
)
	local candidates = {}

	for index, occurrence in ipairs(
		group.occurrences
	) do
		if occurrence ~= excluded then
			table.insert(candidates, {
				index = index,
				occurrence = occurrence,
			})
		end
	end

	if #candidates == 1 then
		complete(candidates[1].occurrence)
		return
	end

	vim.ui.select(candidates, {
		prompt = prompt,

		format_item = function(item)
			return string.format(
				"%02d · %s",
				item.index,
				occurrence_label(
					item.occurrence
				)
			)
		end,
	}, function(choice)
		if choice then
			complete(choice.occurrence)
		end
	end)
end

function M.select_pair(group, selected, complete)
	local occurrences = group.occurrences or {}

	if #occurrences < 2 then
		notify(
			"At least two occurrences are required",
			vim.log.levels.WARN
		)

		return
	end

	if selected then
		choose_occurrence(
			group,
			selected,
			"Select occurrence to compare",
			function(right)
				complete(selected, right)
			end
		)

		return
	end

	if #occurrences == 2 then
		complete(
			occurrences[1],
			occurrences[2]
		)

		return
	end

	choose_occurrence(
		group,
		nil,
		"Select left occurrence",
		function(left)
			choose_occurrence(
				group,
				left,
				"Select right occurrence",
				function(right)
					complete(left, right)
				end
			)
		end
	)
end

function M.open(
	root,
	group,
	left_occurrence,
	right_occurrence,
	callbacks
)
	callbacks = callbacks or {}

	local left, left_error = read_fragment(
		root,
		left_occurrence
	)

	local right, right_error = read_fragment(
		root,
		right_occurrence
	)

	if not left or not right then
		notify(
			left_error or right_error,
			vim.log.levels.ERROR
		)

		return
	end

	local parent_window = api.nvim_get_current_win()
	local parent_hidden = false

	local width = math.floor((vim.o.columns - 8) / 2)
	local height = math.floor(vim.o.lines * 0.8)
	local row = math.floor((vim.o.lines - height) / 2)
	local col = math.floor(
		(vim.o.columns - width * 2 - 4) / 2
	)

	local function create_window(fragment, offset)
		local buffer = create_buffer(fragment)

		local window = api.nvim_open_win(
			buffer,
			false,
			{
				relative = "editor",
				width = width,
				height = height,
				row = row,
				col = col + offset,

				style = "minimal",
				border = "rounded",
				zindex = 200,

				title = ui.fit(
					fragment.relative_path,
					width - 2
				),

				title_pos = "center",
			}
		)

		return window, buffer
	end

	local left_window, left_buffer =
		create_window(left, 0)

	local right_window, right_buffer =
		create_window(right, width + 2)
	local state = {
		left = left,
		right = right,

		left_window = left_window,
		right_window = right_window,

		left_buffer = left_buffer,
		right_buffer = right_buffer,

		closed = false,
	}

	local function valid()
		return not state.closed
			and api.nvim_win_is_valid(left_window)
			and api.nvim_win_is_valid(right_window)
	end

	local function close()
		if state.closed then
			return true
		end

		state.closed = true

		for _, window in ipairs({
			left_window,
			right_window,
		}) do
			if api.nvim_win_is_valid(window) then
				api.nvim_win_close(window, true)
			end
		end

		if api.nvim_win_is_valid(parent_window) then
			if parent_hidden then
				api.nvim_win_set_config(parent_window, {
					hide = false,
				})

				parent_hidden = false
			end

			api.nvim_set_current_win(parent_window)
		end

		return true
	end

	local function current_fragment()
		if api.nvim_get_current_win()
			== right_window then
			return state.right, right_window
		end

		return state.left, left_window
	end

	local function switch_window()
		if not valid() then
			return
		end

		local current = api.nvim_get_current_win()

		api.nvim_set_current_win(
			current == left_window
			and right_window
			or left_window
		)
	end

	local function open_source()
		if not valid() then
			return
		end

		local fragment, window =
			current_fragment()

		local cursor =
			api.nvim_win_get_cursor(window)

		local source_row = fragment.first
			+ cursor[1] - 1

		local source_col = cursor[2]

		if not close() then
			return
		end

		if callbacks.open_source then
			local occurrence =
				vim.deepcopy(fragment.occurrence)

			occurrence.row = source_row - 1
			occurrence.col = source_col

			callbacks.open_source(occurrence)
		end
	end

	local render

	local function swap()
		if not valid() then
			return
		end

		state.left, state.right =
			state.right, state.left

		render()
	end

	local function select_pair()
		if #group.occurrences <= 2 then
			notify(
				"This group contains only two occurrences",
				vim.log.levels.INFO
			)

			return
		end

		M.select_pair(
			group,
			nil,
			function(new_left, new_right)
				if not valid() then
					return
				end

				local a, a_error = read_fragment(
					root,
					new_left
				)

				local b, b_error = read_fragment(
					root,
					new_right
				)

				if not a or not b then
					notify(
						a_error or b_error,
						vim.log.levels.ERROR
					)

					return
				end

				state.left = a
				state.right = b

				render()
			end
		)
	end

	local function setup_keymaps(buffer)
		local function map(key, callback)
			vim.keymap.set(
				"n",
				key,
				callback,
				{
					buffer = buffer,
					silent = true,
					nowait = true,
				}
			)
		end

		map("q", close)
		map("<Tab>", switch_window)
		map("<S-Tab>", switch_window)

		map("s", swap)
		map("p", select_pair)
		map("o", open_source)
		map("<CR>", open_source)

		map("]c", function()
			vim.cmd("normal! ]c")
		end)

		map("[c", function()
			vim.cmd("normal! [c")
		end)

		map("?", function()
			notify(table.concat({
				"Tab / Shift-Tab: Switch side",
				"]c / [c: Navigate changes",
				"s: Swap sides",
				"p: Select another pair",
				"o / Enter: Open source",
				"q: Return to groups",
			}, "\n"))
		end)
	end

	render = function()
		if not valid() then
			return
		end

		api.nvim_win_call(left_window, function()
			vim.cmd("diffoff")
		end)

		api.nvim_win_call(right_window, function()
			vim.cmd("diffoff")
		end)

		state.left_buffer = create_buffer(
			state.left
		)

		state.right_buffer = create_buffer(
			state.right
		)

		configure_window(
			left_window,
			state.left_buffer,
			state.left,
			"LEFT"
		)

		configure_window(
			right_window,
			state.right_buffer,
			state.right,
			"RIGHT"
		)

		setup_keymaps(state.left_buffer)
		setup_keymaps(state.right_buffer)

		for _, window in ipairs({
			left_window,
			right_window,
		}) do
			api.nvim_win_call(window, function()
				vim.cmd("diffthis")

				vim.wo.scrollbind = true
				vim.wo.cursorbind = true
				vim.wo.foldenable = false

				api.nvim_win_set_cursor(
					window,
					{ 1, 0 }
				)
			end)
		end

		api.nvim_set_current_win(left_window)

		vim.cmd("diffupdate")
		vim.cmd("syncbind")
	end

	render()

	if api.nvim_win_is_valid(parent_window) then
		local config = api.nvim_win_get_config(
			parent_window
		)

		if config.relative ~= "" then
			api.nvim_win_set_config(parent_window, {
				hide = true,
			})

			parent_hidden = true
		end
	end

	return {
		state = state,
		close = close,
		render = render,
	}
end

function M.compare(
	root,
	group,
	selected,
	callbacks
)
	M.select_pair(
		group,
		selected,
		function(left, right)
			M.open(
				root,
				group,
				left,
				right,
				callbacks
			)
		end
	)
end

return M
