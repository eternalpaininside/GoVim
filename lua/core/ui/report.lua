local M = {}
local low = require("core.ui.screen")
local renderer = require("core.ui.renderer")
local functional = require("core.ui.functional")
local tables = require("core.ui.components.table")

local function resolve(value, state, screen)
    if type(value) == "function" then return value(state, screen) end
    return value
end

function M.open(spec)
    local state = spec.state or {}
    for name, value in pairs(spec.highlights or {}) do vim.api.nvim_set_hl(0, name, value) end
    state.source_win = state.source_win or vim.api.nvim_get_current_win()
    local tabs = spec.tabs or {}
    local key = spec.tab_key or "tab"
    local function id(tab, index) return type(tab) == "table" and (tab.id or index) or index end
    local function pane()
        for index, tab in ipairs(tabs) do
            if id(tab, index) == state[key] then return type(tab) == "table" and tab or {} end
        end
        return {}
    end
    if #tabs > 0 and state[key] == nil then state[key] = id(tabs[1], 1) end
    local screen = low.open(vim.tbl_extend("force", {}, spec, {
        state = state, state_reference = true, defer = true, tabs = tabs,
        title = resolve(spec.title, state),
        on_close = function(current)
            if spec.return_to 
				and vim.api.nvim_win_is_valid(spec.return_to) then 
				vim.api.nvim_set_current_win(spec.return_to) 
			end
            if spec.on_close then 
				spec.on_close(current) 
			end
        end,
        after_render = function(current)
            if type(spec.title) == "function" then 
				current.window:configure({ title = spec.title(state, current), title_pos = "center" }) end
            if spec.after_render then spec.after_render(current) end
        end,
        components = function(_, current)
            local content = pane()
            local items = {}
            if #tabs > 0 and spec.tab_bar ~= false then
                items[#items + 1] = vim.tbl_extend("force", { type = "tabs", items = tabs, padding = "  ", gap = "  " }, spec.tab_style or {})
            end
            items[#items + 1] = { type = "group", items = spec.header or {} }
            items[#items + 1] = { type = "group", items = content.components or spec.components or {} }
            return items
        end,
        footer = function(_, current)
            if state.refreshing and spec.busy_footer then return spec.busy_footer end
            return resolve(pane().footer or spec.footer, state, current) or ""
        end,
    }))
    local selected = {}
    function screen:row(table_id)
        local line = vim.api.nvim_win_get_cursor(self.window.win)[1]
        local component = (self.document.row_tables or {})[line]
        if table_id and (not component or component.id ~= table_id) then return end
        return (self.document.rows or {})[line]
    end
    function screen:item()
        local action = self:selected_action()
        return type(action) == "table" and action or self:row()
    end
    function screen:source()
        local action = self:selected_action()
        if type(action) == "table" and action.jump then action.jump(self); return end
        local line = vim.api.nvim_win_get_cursor(self.window.win)[1]
        local component = (self.document.row_tables or {})[line]
        if component and component.on_open then component.on_open(self:row(), self)
        elseif component and component.on_select and not component.expandable then self:activate() end
    end
    function screen:first(table_id)
        if table_id then tables.select_first({ id = table_id }, self); return end
        local rows = vim.tbl_keys(self.document.ids)
        table.sort(rows)
        if rows[1] then vim.api.nvim_win_set_cursor(self.window.win, { rows[1], 0 }) end
    end
    function screen:move(direction, table_id)
        if table_id then tables.move({ id = table_id }, self, direction); return end
        local rows = vim.tbl_keys(self.document.ids)
        table.sort(rows)
        local current = vim.api.nvim_win_get_cursor(self.window.win)[1]
        if direction < 0 then
            for index = #rows, 1, -1 do if rows[index] < current then vim.api.nvim_win_set_cursor(self.window.win, { rows[index], 0 }); return end end
        else
            for _, row in ipairs(rows) do if row > current then vim.api.nvim_win_set_cursor(self.window.win, { row, 0 }); return end end
        end
    end
    function screen:remember(tab, selection) selected[tab] = selection end
    function screen:switch_tab(tab)
        if not self:valid() or state[key] == tab then return end
        selected[state[key]] = self:selected_id()
        state[key] = tab
        self.document, state.document = nil, nil
        vim.api.nvim_win_set_cursor(self.window.win, { 1, 0 })
        self:render(selected[tab])
    end
    screen.options.on_tab = function(tab) screen:switch_tab(tab) end
    function screen:reload()
        if not self:valid() or not spec.load then return end
        local rows = spec.load(state, self)
        if rows ~= nil then state[spec.load_key or "entries"] = rows end
        local selected_id = self:selected_id()
        self:render()
        if selected_id and self:selected_id() ~= selected_id and spec.main_table then self:first(spec.main_table) end
    end
    function screen:load(command, selection)
        if state.refreshing then return end
        state.refreshing = true
        self:render()
        local finished = false
        local function done(data, err)
            if finished then return end
            finished = true
            vim.schedule(function()
                if not self:valid() then return end
                state.refreshing = false
                if data then
                    state[command.target or "result"] = data
                    if command.loaded then command.loaded(data, state, self) end
                elseif err or command.error then vim.notify(tostring(err or command.error), vim.log.levels.ERROR) end
                self:render()
                if command.focus then self.window:focus() end
            end)
        end
        local ok, err = pcall(command.load, state, done, self, selection)
        if not ok then done(nil, err) end
    end
    function screen:command(command)
        if not self:valid() then return end
        if type(command) == "function" then command(self:item(), state, self); return end
        if command.when and not command.when(state, self) then return end
        local row
        if command.row then row = command.row(self:item(), state, self)
        elseif command.raw then row = self:row() else row = self:item() end
        if command.selected and row == nil then return end
        local target = command.state and command.state(state, self) or state
        if not target then return end
        local function complete(value)
            if not self:valid() then return end
            if command.accept and not command.accept(value) then return end
            local ok = true
            if command.replace then
                local data, err = command.replace(row, state, self, value)
                if data == nil then
                    if err then vim.notify(err, vim.log.levels.ERROR) end
                    return
                end
                state[command.target or "result"] = data
            end
            if command.close then self:close() end
            if command.run then ok = command.run(row, state, self, value) end
            if command.tab ~= nil and self:valid() then self:switch_tab(resolve(command.tab, state, self)) end
            if command.refresh and self:valid() and (ok ~= false or command.refresh_on_error) then self:render() end
            if command.reload and self:valid() and ok ~= false then self:reload() end
            if command.reset and self:valid() then self:first(type(command.reset) == "string" and command.reset or nil) end
        end
        if command.load and state.refreshing then return end
        if command.pick then
            command.pick(state, function(value)
                if value == nil or not self:valid() then return end
                if command.load then self:load(command, value) else complete(value) end
            end)
            return
        end
        if command.load then self:load(command); return end
        if command.source then
            local location = command.source(row, state, self)
            require("core.ui.source").open(location, self)
            return
        end
        if command.field then
            local field = command.field
            local function change(value)
                if value == nil or not self:valid() then return end
                target[field] = value
                if command.after then command.after(value, state, self) end
                self:render()
                if command.reset then self:first(type(command.reset) == "string" and command.reset or nil) end
            end
            if command.toggle then change(not target[field]); return end
            if command.cycle then
                local index = 1
                for n, value in ipairs(command.cycle) do if value == target[field] then index = n end end
                change(command.cycle[index % #command.cycle + 1]); return
            end
            local choices = resolve(command.choices, state, self)
            if choices then
                local function chosen(value)
                    if value == nil then return end
                    change(type(value) == "table" and (value.value or value.key or value.id) or value)
                end
                if command.picker == "choice" then
                    require("core.ui.choice").open({ title = resolve(command.prompt, state, self), items = choices, current = target[field], on_select = change })
                else
                    vim.ui.select(choices, { prompt = resolve(command.prompt, state, self) or "Select " .. field,
                        format_item = function(value)
                            if command.format_item then return command.format_item(value, state, self) end
                            if type(value) == "table" then
                                local label = value.label or value.name or tostring(value.value)
                                return label .. ((value.value or value.key or value.id) == target[field] and " (active)" or "")
                            end
                            return command.labels and command.labels[value] or tostring(value)
                        end }, chosen)
                end
            else vim.ui.input({ prompt = resolve(command.prompt, state, self) or field .. ": ", default = tostring(target[field] or "") }, change) end
            return
        end
        if command.input then
            vim.ui.input({ prompt = command.prompt or "Snapshot name: ",
                default = command.default and command.default(row, state) or "" }, function(value) if value ~= nil then complete(value) end end)
        elseif command.confirm then
            require("core.ui.actions").confirm(type(command.confirm) == "function" and command.confirm(row, state) or command.confirm,
                command.label or "Delete", function() complete() end)
        else complete() end
    end
    screen.options.actions = vim.tbl_extend("force", {
        o = function() screen:source() end,
    }, spec.actions or {})
    local keys = {}
    for hotkey in pairs(spec.commands or {}) do keys[hotkey] = true end
    for _, tab in ipairs(tabs) do
        if type(tab) == "table" then for hotkey in pairs(tab.commands or {}) do keys[hotkey] = true end end
    end
    for hotkey in pairs(keys) do
        screen.options.actions[hotkey] = function()
            local command = (pane().commands or {})[hotkey] or (spec.commands or {})[hotkey]
            if command then screen:command(command) end
        end
    end
    function screen:completion(tab)
        return function(selected_id)
            if self:valid() and (tab == nil or state[key] == tab) then self:render(selected_id) end
        end
    end
    if spec.navigation then
        for hotkey, direction in pairs({ j = 1, k = -1, ["<Down>"] = 1, ["<Up>"] = -1 }) do
            screen.options.actions[hotkey] = function() screen:move(direction, spec.main_table) end
        end
    end
    if spec.load then state[spec.load_key or "entries"] = spec.load(state, screen) end
    screen:render()
    if spec.select_first then screen:first(spec.main_table) end
    if spec.initial_cursor then
        local position = spec.initial_cursor
        local row = math.max(1, math.min(position[1], vim.api.nvim_buf_line_count(screen.window.buf)))
        local line = vim.api.nvim_buf_get_lines(screen.window.buf, row - 1, row, false)[1] or ""
        vim.api.nvim_win_set_cursor(screen.window.win, { row, math.min(position[2] or 0, #line) })
    end
    return screen
end

return M
