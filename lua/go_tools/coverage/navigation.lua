local M = {}

local function notify(message, level)
	require("snacks").notifier.notify(
		message,
		level or vim.log.levels.INFO,
		{
			id = "go_coverage_navigation",
			title = "Go Coverage",
			timeout = 2000,
		}
	)
end

local function normalize(path)
	return vim.uv.fs_realpath(path)
		or vim.fs.normalize(path)
end

local function resolve_path(result, path)
	-- Absolute path.
	if path:sub(1, 1) == "/" then
		return normalize(path)
	end

	-- Module-relative path.
	if not result.module then
		return nil
	end

	local prefix = result.module .. "/"

	if path:sub(1, #prefix) ~= prefix then
		return nil
	end

	local relative = path:sub(#prefix + 1)

	return normalize(
		vim.fs.joinpath(result.root, relative)
	)
end

local function is_fresh(file, result)
    local history = require("go_tools.coverage.history")

    file = vim.uv.fs_realpath(file)
        or vim.fs.normalize(file)

    if result.files[file] then
        return history.is_fresh(result, file)
    end

    if not result.module then
        return false
    end

    local prefix = result.root .. "/"

    if file:sub(1, #prefix) ~= prefix then
        return false
    end

    local relative = file:sub(#prefix + 1)

    local profile_path = result.module
        .. "/"
        .. relative

    return history.is_fresh(
        result,
        profile_path
    )
end

local function collect_targets(result, scope)
	local targets = {}

	local current_file = normalize(
		vim.api.nvim_buf_get_name(0)
	)

	for path, file_data in pairs(result.files) do
		local file = resolve_path(result, path)

		if file
			and (scope == "project" or file == current_file)
			and is_fresh(file, result) then
			for _, block in ipairs(file_data.blocks) do
				if block.count == 0 then
					table.insert(targets, {
						file = file,
						row = block.start_line,
						col = block.start_col - 1,
						statements = block.statements,
					})
				end
			end
		end
	end

	table.sort(targets, function(a, b)
		if a.file ~= b.file then
			return a.file < b.file
		end

		if a.row ~= b.row then
			return a.row < b.row
		end

		return a.col < b.col
	end)

	return targets
end

local function is_before(a, b)
	if a.file ~= b.file then
		return a.file < b.file
	end

	if a.row ~= b.row then
		return a.row < b.row
	end

	return a.col < b.col
end

local function find_next(targets, current)
	for i, target in ipairs(targets) do
		if is_before(current, target) then
			return i
		end
	end

	return 1
end

local function find_previous(targets, current)
	for i = #targets, 1, -1 do
		if is_before(targets[i], current) then
			return i
		end
	end

	return #targets
end

local function jump(target)
	local current_file = normalize(
		vim.api.nvim_buf_get_name(0)
	)

	if current_file ~= target.file then
		local ok, err = pcall(
			vim.cmd,
			"edit " .. vim.fn.fnameescape(target.file)
		)

		if not ok then
			notify(tostring(err), vim.log.levels.ERROR)
			return false
		end
	end

	local buf = vim.api.nvim_get_current_buf()

	local line_count =
		vim.api.nvim_buf_line_count(buf)

	if target.row < 1 or target.row > line_count then
		notify("Coverage position is outdated")
		return false
	end

	local line = vim.api.nvim_buf_get_lines(
		buf,
		target.row - 1,
		target.row,
		false
	)[1] or ""

	local col = math.max(
		0,
		math.min(target.col, #line - 1)
	)

	vim.api.nvim_win_set_cursor(
		0,
		{ target.row, col }
	)

	-- Open folds and center the cursor.
	vim.cmd("normal! zvzz")

	return true
end

function M.navigate(direction, scope)
	scope = scope or "file"

	if vim.bo.filetype ~= "go" then
		return
	end

	local result = require("go_tools.coverage").get_result()

	if not result then
		notify(
			"No coverage results",
			vim.log.levels.WARN
		)
		return
	end

	local targets = collect_targets(result, scope)

	if #targets == 0 then
		notify(
			"No current uncovered blocks ["
			.. scope .. "]"
		)
		return
	end

	local cursor = vim.api.nvim_win_get_cursor(0)

	local current = {
		file = normalize(
			vim.api.nvim_buf_get_name(0)
		),
		row = cursor[1],
		col = cursor[2],
	}

	local index

	if direction > 0 then
		index = find_next(targets, current)
	else
		index = find_previous(targets, current)
	end

	local target = targets[index]

	if not jump(target) then
		return
	end

	notify(string.format(
		"Uncovered block %d/%d\n"
		.. "%s:%d\n"
		.. "Statements: %d",
		index,
		#targets,
		vim.fs.basename(target.file),
		target.row,
		target.statements
	))
end

function M.next()
	M.navigate(1, "file")
end

function M.previous()
	M.navigate(-1, "file")
end

function M.next_project()
	M.navigate(1, "project")
end

function M.previous_project()
	M.navigate(-1, "project")
end

return M
