local M = {}

function M.editor(filetype)
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.api.nvim_win_get_config(win).relative == "" and vim.bo[buf].buftype == "" and vim.bo[buf].filetype == filetype then return win end
    end
end

function M.open(location, screen)
    if type(location) == "string" then location = { path = location } end
    if not location then return end
    local path = location.path or location.file
    if location.root and path and path:sub(1, 1) ~= "/" then path = vim.fs.joinpath(location.root, path) end
    if not path or vim.fn.filereadable(path) ~= 1 then
        if location.error then vim.notify(location.error, vim.log.levels.WARN) end
        return
    end
    local target = location.win or (location.editor and M.editor(location.editor))
    if location.editor and not target then vim.notify("Editor window not found", vim.log.levels.WARN); return end
    target = target or screen.state.source_win or screen.window.previous_win
    if location.on_open then location.on_open(vim.api.nvim_win_get_cursor(screen.window.win)) end
    screen:close()
    for _, win in ipairs(location.close_windows or {}) do
        if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
    end
    if target and vim.api.nvim_win_is_valid(target) then vim.api.nvim_set_current_win(target) end
    vim.cmd.edit(vim.fn.fnameescape(path))
    if location.row then
        local row = math.max(1, math.min(location.row + (location.zero_based and 1 or 0), vim.api.nvim_buf_line_count(0)))
        local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1] or ""
        vim.api.nvim_win_set_cursor(0, { row, math.max(0, math.min(location.col or 0, #line)) })
    end
    vim.cmd("normal! " .. (location.reveal == false and "zz" or "zvzz"))
end

return M
