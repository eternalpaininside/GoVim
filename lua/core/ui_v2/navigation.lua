local M = {}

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

function M.move(screen, direction, count)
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

	count = count or 1

	if direction > 0 then
		for index, row in ipairs(rows) do
			if row > current then
				target = rows[
				math.min(#rows, index + count - 1)
				]

				break
			end
		end
	else
		for index = #rows, 1, -1 do
			if rows[index] < current then
				target = rows[
				math.max(1, index - count + 1)
				]

				break
			end
		end
	end

	if target then
		screen.window:set_cursor(target, 0)

		M.cursor_changed(screen)
	end
end

function M.first(screen)
	local document = screen.document

	local target = document
		and document:first_selectable()

	screen.window:set_cursor(target or 1, 0)

	reveal_header(screen)
	M.cursor_changed(screen)
end

function M.last(screen)
	local rows = screen.document
		and screen.document.selectable

	if rows and rows[#rows] then
		screen.window:set_cursor(rows[#rows], 0)
		M.cursor_changed(screen)
	end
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

	screen.window:set_cursor(target or 1, 0)

	local cursor = screen.window:cursor()
	local size = screen.window:size()

	local view = vim.deepcopy(saved.view)

	view.lnum = cursor[1]
	view.col = cursor[2]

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
	local function move(screen, direction)
		local rows = screen.document
			and screen.document.selectable

		if not rows or #rows == 0 then
			vim.cmd(
				"normal! "
				.. vim.v.count1
				.. (direction > 0 and "j" or "k")
			)
			return
		end

		M.move(screen, direction, vim.v.count1)
	end

	for _, key in ipairs({ "j", "<Down>" }) do
		events:set_default(key, function(screen)
			move(screen, 1)
		end)
	end

	for _, key in ipairs({ "k", "<Up>" }) do
		events:set_default(key, function(screen)
			move(screen, -1)
		end)
	end

	events:set_default("gg", function(screen)
		if #screen.document.selectable == 0 then
			vim.cmd("normal! gg")
		else
			M.first(screen)
		end
	end)

	events:set_default("G", function(screen)
		if #screen.document.selectable == 0 then
			vim.cmd("normal! G")
		else
			M.last(screen)
		end
	end)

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
