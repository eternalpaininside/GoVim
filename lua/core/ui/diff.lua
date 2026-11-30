local M = {}
local api = vim.api
local windows = require("core.ui.window")
local functional = require("core.ui.functional")

-- Two source panes share one lifecycle. Fragment loading and pair selection
-- belong to the caller; this component only displays and navigates them.
function M.open(options)
    local parent = api.nvim_get_current_win()
    local state = { left = options.left, right = options.right, closed = false }
    local panes = {}
    local group, hidden
    local function geometry()
        local width = math.max(1, math.floor((vim.o.columns - 8) / 2))
        local height = math.max(1, math.min(math.floor(vim.o.lines * 0.8), vim.o.lines - 4))
        return width, height, math.max(0, math.floor((vim.o.lines - height) / 2)),
            math.max(0, math.floor((vim.o.columns - width * 2 - 4) / 2))
    end
    local function valid()
        return not state.closed and panes[1]:valid() and panes[2]:valid()
    end
    local function close()
        if state.closed then return true end
        state.closed = true
        if group then pcall(api.nvim_del_augroup_by_id, group) end
        for _, pane in ipairs(panes) do pane:close() end
        if api.nvim_win_is_valid(parent) then
            if hidden then api.nvim_win_set_config(parent, { hide = false }) end
            api.nvim_set_current_win(parent)
        end
        return true
    end
    local width, height, row, col = geometry()
    for index = 1, 2 do
        panes[index] = windows.open({
            width = width, height = height, row = row, col = col + (index - 1) * (width + 2),
            filetype = options.filetype or "go", enter = false, zindex = 200,
            restore_focus = false, on_close = close,
        })
    end
    state.left_window, state.right_window = panes[1].win, panes[2].win
    state.left_buffer, state.right_buffer = panes[1].buf, panes[2].buf
    local function render()
        if not valid() then return end
        local w, h, r, c = geometry()
        for index, side in ipairs({ "left", "right" }) do
            local pane, fragment = panes[index], state[side]
            api.nvim_win_call(pane.win, function() vim.cmd("diffoff") end)
            pane:set_lines(fragment.lines)
            pane:configure({ width = w, height = h, row = r, col = c + (index - 1) * (w + 2),
                title = functional.fit(string.format("%s: %s [%d-%d]", side:upper(),
                    fragment.relative_path or fragment.path or "", fragment.first or 1,
                    fragment.last or #fragment.lines), math.max(1, w - 2)), title_pos = "center" })
            local wo = vim.wo[pane.win]
            wo.number, wo.cursorline, wo.list = true, true, false
            wo.numberwidth = 6
            wo.statuscolumn = string.format("%%{v:virtnum == 0 ? v:lnum + %d : ''}%%= ", (fragment.first or 1) - 1)
            pcall(vim.treesitter.start, pane.buf, options.filetype or "go")
            api.nvim_win_call(pane.win, function()
                vim.cmd("diffthis")
                vim.wo.scrollbind, vim.wo.cursorbind, vim.wo.foldenable = true, true, false
            end)
        end
        api.nvim_win_call(panes[1].win, function() vim.cmd("diffupdate"); vim.cmd("syncbind") end)
    end
    local function switch()
        if valid() then
            api.nvim_set_current_win(api.nvim_get_current_win() == panes[1].win and panes[2].win or panes[1].win)
        end
    end
    local function source()
        if not valid() then return end
        local index = api.nvim_get_current_win() == panes[2].win and 2 or 1
        local fragment = index == 1 and state.left or state.right
        local cursor = api.nvim_win_get_cursor(panes[index].win)
        close()
        if options.on_source then options.on_source(fragment, (fragment.first or 1) + cursor[1] - 1, cursor[2]) end
    end
    for _, pane in ipairs(panes) do
        pane:map("q", close)
        pane:map("<Esc>", close)
        pane:map("<Tab>", switch)
        pane:map("<S-Tab>", switch)
        pane:map("s", function() state.left, state.right = state.right, state.left; render() end)
        pane:map("p", function()
            if options.on_pair then options.on_pair(function(left, right)
                if not valid() then return end
                state.left, state.right = left, right
                render()
            end) end
        end)
        pane:map("o", source)
        pane:map("<CR>", source)
        for _, key in ipairs({ "]c", "[c" }) do pane:map(key, function() vim.cmd("normal! " .. key) end) end
        pane:map("?", function()
            vim.notify("Tab / Shift-Tab: Switch side\n]c / [c: Navigate changes\ns: Swap sides\np: Select another pair\no / Enter: Open source\nq: Return to groups")
        end)
    end
    group = api.nvim_create_augroup("GoVimUI_Diff_" .. panes[1].buf, { clear = true })
    api.nvim_create_autocmd("VimResized", { group = group, callback = function() vim.schedule(render) end })
    render()
    if api.nvim_win_is_valid(parent) and api.nvim_win_get_config(parent).relative ~= "" then
        api.nvim_win_set_config(parent, { hide = true }); hidden = true
    end
    panes[1]:focus()
    return { state = state, close = close, render = render }
end

return M
