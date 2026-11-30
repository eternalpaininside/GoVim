local M = {}

function M.breadcrumb(state, tree)
    local names = {}
    local function label(node) return tree and tree.label and tree.label(node) or node.name end
    for _, frame in ipairs(state.stack or {}) do names[#names + 1] = label(frame.node) end
    if state.node then names[#names + 1] = label(state.node) end
    return table.concat(names, " / ")
end

function M.open(spec)
    local state = spec.state or {}
    local tree = assert(spec.tree)
    state.node, state.stack = state.node or spec.root, state.stack or {}
    local commands = vim.tbl_extend("force", {}, spec.commands or {})
    local function enter(row, _, screen)
        if not row then return end
        if tree.leaf and tree.leaf(row, state) then
            if tree.open then tree.open(row, state, screen) end
            return
        end
        state.stack[#state.stack + 1] = { node = state.node, selected = screen:selected_id() }
        state.node = row
        screen:render()
        screen:first(spec.main_table)
    end
    commands["<CR>"] = { run = function(row, current, screen) enter(screen:row(spec.main_table), current, screen) end }
    commands["<BS>"] = { run = function(_, _, screen)
        local previous = table.remove(state.stack)
        if not previous then return end
        state.node = previous.node
        screen:render(previous.selected)
        if not previous.selected or screen:selected_id() ~= previous.selected then screen:first(spec.main_table) end
    end }
    local screen = require("core.ui.report").open(vim.tbl_extend("force", {}, spec, {
        state = state, commands = commands, select_first = true, navigation = true,
    }))
    function screen:breadcrumb() return M.breadcrumb(state, tree) end
    return screen
end

return M
