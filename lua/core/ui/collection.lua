local M = {}

-- A tabbed collection supplies its own domain selector and expansion policy.
-- The framework owns routing, focus memory, controls and shared key bindings.
function M.open(spec)
    local tabs, state = spec.tabs, spec.state or {}
    local function pane(tab)
        for index, item in ipairs(tabs) do if (item.id or index) == tab then return item end end
        return {}
    end
    local function list(tab)
        local descriptor = pane(tab).list
        if descriptor then return descriptor.provider, state[descriptor.state or tab], descriptor end
    end
    local function current() local _, current_state = list(state.tab); return current_state end
    local function rows(tab)
        local provider, current_state, descriptor = list(tab)
        return provider.select(descriptor.rows(state), current_state, descriptor.index and descriptor.index(state))
    end
    local function active() return current() ~= nil end
    local commands = {
        f = { when = function() local provider = list(state.tab); return provider and provider.filters ~= nil end,
            state = current, field = "filter", choices = function() local p = list(state.tab); return p.filters end,
            labels = spec.filter_labels, prompt = function() return "Filter " .. state.tab end },
        s = { when = active, state = current, field = "sort", choices = function() local p = list(state.tab); return p.sorts end,
            prompt = function() return "Sort " .. state.tab end },
        ["/"] = { when = active, state = current, field = "search", prompt = function() return "Search " .. state.tab .. ": " end },
        d = { when = active, state = current, field = "descending", toggle = true },
        zR = { when = active, refresh = true, run = function() local p, s = list(state.tab); p.expand_all(s, rows(state.tab)) end },
        zM = { when = active, refresh = true, run = function() local p, s = list(state.tab); p.collapse_all(s) end },
        x = { when = active, refresh = true, run = function()
            local p, s = list(state.tab)
            if p.filters then s.filter = "all" end
            s.search = ""
        end },
    }
    commands.s.format_item = function(value)
        local provider, _, descriptor = list(state.tab)
        return (descriptor.sort_labels or provider.sort_labels or {})[value] or value
    end
    commands["<CR>"] = { run = function(action, _, screen)
        if not action then return end
        local route = (spec.routes or {})[action.kind]
        if not route then return end
        if route.source then require("core.ui.source").open(route.source(action, state), screen); return end
        local provider, target_state, descriptor = list(route.tab)
        local row = route.row(action)
        if state.tab == route.tab then provider.toggle(target_state, row); screen:render()
        else
            if provider.filters then target_state.filter = "all" end
            target_state.search = ""
            provider.expand(target_state, row)
            screen:remember(route.tab, descriptor.id(row))
            screen:switch_tab(route.tab)
        end
    end }
    local screen = require("core.ui.report").open(vim.tbl_extend("force", {}, spec, {
        commands = vim.tbl_extend("force", commands, spec.commands or {}),
    }))
    if not spec.legacy_controller then return screen end
    return {
        window = screen.window, state = screen.state,
        render = function() screen:render() end,
        switch_tab = function(tab) screen:switch_tab(tab) end,
        refresh = function() screen:command(spec.commands.r) end,
    }
end
return M
