local M = {}

local view = require("core.ui.settings.view")

local function clamp(value, minimum, maximum)
	return math.max(
		minimum,
		math.min(value, maximum)
	)
end

function M.get_category(state)
	return state.categories[state.category]
end

function M.get_option(state)
	local category = M.get_category(state)

	if not category then
		return nil
	end

	return category.options[state.option]
end

function M.initialize(state)
	state.category = 1
	state.option = 1
	state.focus = "settings"

	state.positions = {}
	state.scroll_positions = {}
end

local function get_scroll(window)
	if not window:valid() then
		return 1
	end

	return vim.api.nvim_win_call(
		window.win,
		function()
			return vim.fn.winsaveview().topline
		end
	)
end

local function restore_scroll(window, topline)
	if not window:valid() then
		return
	end

	vim.api.nvim_win_call(
		window.win,
		function()
			local current = vim.fn.winsaveview()

			local height =
				vim.api.nvim_win_get_height(
					window.win
				)

			local maximum = math.max(
				1,
				vim.api.nvim_buf_line_count(
					window.buf
				) - height + 1
			)

			topline = clamp(
				topline,
				1,
				maximum
			)

			if current.lnum < topline then
				topline = current.lnum
			elseif current.lnum >= topline + height then
				topline = current.lnum - height + 1
			end

			current.topline = math.max(1, topline)

			vim.fn.winrestview(current)
		end
	)
end

function M.save_position(windows, state)
	local category = M.get_category(state)

	if not category then
		return
	end

	state.positions[category.id] =
		state.option

	state.scroll_positions[category.id] =
		get_scroll(windows.settings)
end

function M.restore_position(windows, state)
	local category = M.get_category(state)

	if not category then
		return
	end

	local topline =
		state.scroll_positions[category.id] or 1

	restore_scroll(
		windows.settings,
		topline
	)
end

function M.focus(windows, state)
	local window = state.focus == "categories"
		and windows.categories
		or windows.settings

	window:focus()
end

function M.refresh(windows, state)
	local topline = get_scroll(
		windows.settings
	)

	view.render_categories(
		windows.categories,
		state
	)

	view.render_settings(
		windows.settings,
		state
	)

	view.render_footer(
		windows.footer,
		state
	)

	restore_scroll(
		windows.settings,
		topline
	)
end

function M.set_focus(windows, state, focus)
	if focus ~= "categories"
		and focus ~= "settings" then
		return
	end

	state.focus = focus

	M.refresh(windows, state)
	M.focus(windows, state)
end

function M.switch_focus(windows, state)
	local focus = state.focus == "categories"
		and "settings"
		or "categories"

	M.set_focus(
		windows,
		state,
		focus
	)
end

function M.select_category(windows, state, index)
	index = clamp(
		index,
		1,
		#state.categories
	)

	if index == state.category then
		return
	end

	M.save_position(windows, state)

	state.category = index

	local category = M.get_category(state)

	state.option = clamp(
		state.positions[category.id] or 1,
		1,
		#category.options
	)

	view.render_categories(
		windows.categories,
		state
	)

	view.render_category_header(
		windows.category_header,
		state
	)

	view.render_settings(
		windows.settings,
		state
	)

	M.restore_position(windows, state)
end

function M.select_option(windows, state, index)
	local category = M.get_category(state)

	if not category or #category.options == 0 then
		return
	end

	index = clamp(
		index,
		1,
		#category.options
	)

	if index == state.option then
		return
	end

	local topline = get_scroll(
		windows.settings
	)

	state.option = index
	state.positions[category.id] = index

	view.render_settings(
		windows.settings,
		state
	)

	restore_scroll(
		windows.settings,
		index == 1 and 1 or topline
	)

	state.scroll_positions[category.id] =
		get_scroll(windows.settings)
end

function M.move(windows, state, direction)
	if state.focus == "categories" then
		M.select_category(
			windows,
			state,
			state.category + direction
		)
	else
		M.select_option(
			windows,
			state,
			state.option + direction
		)
	end
end

function M.first(windows, state)
	if state.focus == "categories" then
		M.select_category(
			windows,
			state,
			1
		)
	else
		M.select_option(
			windows,
			state,
			1
		)
	end
end

function M.last(windows, state)
	if state.focus == "categories" then
		M.select_category(
			windows,
			state,
			#state.categories
		)
	else
		local category = M.get_category(state)

		M.select_option(
			windows,
			state,
			#category.options
		)
	end
end

function M.page(windows, state, direction)
	local window = state.focus == "categories"
		and windows.categories
		or windows.settings

	if not window:valid() then
		return
	end

	local rows = state.focus == "categories"
		and state.category_rows
		or state.setting_rows

	local index = state.focus == "categories"
		and state.category
		or state.option

	local current = rows[index]

	if not current then
		return
	end

	local height = window:size().height

	local target = current
		+ direction * math.max(1, height - 2)

	local nearest = index
	local distance = math.huge

	for candidate, row in ipairs(rows) do
		local allowed = direction > 0
			and candidate > index
			or direction < 0
			and candidate < index

		if allowed then
			local difference = math.abs(
				row - target
			)

			if difference < distance then
				nearest = candidate
				distance = difference
			end
		end
	end

	if state.focus == "categories" then
		M.select_category(
			windows,
			state,
			nearest
		)
	else
		M.select_option(
			windows,
			state,
			nearest
		)
	end
end

function M.bind(windows, state)
	local panels = {
		windows.categories,
		windows.settings,
	}

	for _, window in ipairs(panels) do
		window:map("j", function()
			M.move(windows, state, 1)
		end)

		window:map("k", function()
			M.move(windows, state, -1)
		end)

		window:map("<Down>", function()
			M.move(windows, state, 1)
		end)

		window:map("<Up>", function()
			M.move(windows, state, -1)
		end)

		window:map("<Tab>", function()
			M.switch_focus(windows, state)
		end)

		window:map("<S-Tab>", function()
			M.switch_focus(windows, state)
		end)

		window:map("<Left>", function()
			M.set_focus(
				windows,
				state,
				"categories"
			)
		end)

		window:map("<Right>", function()
			M.set_focus(
				windows,
				state,
				"settings"
			)
		end)

		window:map("h", function()
			M.set_focus(
				windows,
				state,
				"categories"
			)
		end)

		window:map("l", function()
			M.set_focus(
				windows,
				state,
				"settings"
			)
		end)

		window:map("gg", function()
			M.first(windows, state)
		end)

		window:map("G", function()
			M.last(windows, state)
		end)

		window:map("<C-d>", function()
			M.page(windows, state, 1)
		end)

		window:map("<C-u>", function()
			M.page(windows, state, -1)
		end)
	end
end

return M
