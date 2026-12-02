local M = {}

local function is_selectable_mode(screen)
	return screen.options.navigation == "selectable"
end

local function reveal_header(screen)
	vim.api.nvim_win_call(
		screen.window.win,
		function()
			local view = vim.fn.winsaveview()

			view.topline = 1

			vim.fn.winrestview(view)
		end
	)
end

function M.cursor_changed(screen)
	local row = screen:selected()

	if not row or not row.selectable then
		return
	end

	local component = row.component

	if component and component.on_cursor then
		component.on_cursor(
			row.data,
			screen,
			row
		)
	end
end

local function move_normal(screen, direction, count)
	vim.api.nvim_win_call(
		screen.window.win,
		function()
			vim.cmd(
				"normal! "
				.. (count or 1)
				.. (direction > 0 and "j" or "k")
			)
		end
	)
end

function M.move(screen, direction, count)
	count = count or 1

	if not is_selectable_mode(screen) then
		move_normal(screen, direction, count)
		return
	end

	local document = screen.document

	if not document then
		return
	end

	local rows = document.selectable

	if #rows == 0 then
		return
	end

	local current = screen.window:cursor()[1]
	local target

	if direction > 0 then
		for index, row in ipairs(rows) do
			if row > current then
				target = rows[
				math.min(#rows, index + count - 1)
				]
				break
			end
		end

		target = target or rows[#rows]
	else
		for index = #rows, 1, -1 do
			if rows[index] < current then
				target = rows[
				math.max(1, index - count + 1)
				]
				break
			end
		end

		target = target or rows[1]
	end

	screen.window:set_cursor(target, 0)

	if direction < 0 and target == rows[1] then
		reveal_header(screen)
	end
	M.cursor_changed(screen)
end

function M.first(screen)
	local target = 1

	if is_selectable_mode(screen) then
		target = screen.document
			and screen.document:first_selectable()
			or 1
	end

	screen.window:set_cursor(target, 0)

	reveal_header(screen)
	M.cursor_changed(screen)
end

function M.last(screen)
	local document = screen.document

	if not document then
		return
	end

	local target = #document.lines

	if is_selectable_mode(screen) then
		local rows = document.selectable
		target = rows[#rows] or 1
	end

	screen.window:set_cursor(
		math.max(1, target),
		0
	)

	M.cursor_changed(screen)
end

function M.save(screen)
	if not screen:valid() then
		return nil
	end

	local selected = screen:selected()

	return {
		id = selected and selected.id,

		selectable = selected
			and selected.selectable,

		cursor = screen.window:cursor(),

		view = vim.api.nvim_win_call(
			screen.window.win,
			function()
				return vim.fn.winsaveview()
			end
		),
	}
end

function M.restore(screen, saved)
	if not screen:valid() then
		return
	end

	if not saved then
		M.first(screen)
		return
	end

	local document = screen.document
	local target

	if saved.id ~= nil then
		target = document:find(saved.id)
	end

	if not target then
		if saved.selectable then
			target = document:first_selectable()
		else
			target = saved.cursor[1]
		end
	end

	if is_selectable_mode(screen) then
		local row = target
			and document:get_row(target)

		if not row or not row.selectable then
			target = document:first_selectable()
		end
	end

	local col = is_selectable_mode(screen)
		and 0
		or saved.cursor[2]

	screen.window:set_cursor(target or 1, col)

	local cursor = screen.window:cursor()
	local size = screen.window:size()

	local view = vim.deepcopy(saved.view)

	view.lnum = cursor[1]
	view.col = cursor[2]

	if vim.wo[screen.window.win].wrap then
		view.leftcol = 0
	end

	local max_topline = math.max(
		1,
		#document.lines - size.height + 1
	)

	view.topline = math.max(
		1,
		math.min(view.topline, max_topline)
	)

	if cursor[1] < view.topline then
		view.topline = cursor[1]
	elseif cursor[1] >= view.topline + size.height then
		view.topline = cursor[1] - size.height + 1
	end

	vim.api.nvim_win_call(
		screen.window.win,
		function()
			vim.fn.winrestview(view)
		end
	)
end

function M.activate(screen)
	local row = screen:selected()

	if not row or not row.selectable then
		return
	end

	local component = row.component

	if component and component.on_select then
		component.on_select(row.data, screen, row)
	end
end

function M.bind(events)
	for _, key in ipairs({ "j", "<Down>" }) do
		events:set_default(key, function(screen)
			M.move(screen, 1, vim.v.count1)
		end)
	end

	for _, key in ipairs({ "k", "<Up>" }) do
		events:set_default(key, function(screen)
			M.move(screen, -1, vim.v.count1)
		end)
	end

	events:set_default("gg", M.first)
	events:set_default("G", M.last)
	events:set_default("<CR>", M.activate)
end

function M.first_selectable(screen)
	local rows = screen.document
		and screen.document.selectable

	if rows and rows[1] then
		screen.window:set_cursor(rows[1], 0)
	else
		M.first(screen)
	end
end

return M
