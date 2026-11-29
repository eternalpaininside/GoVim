local window = require("core.ui.window")
local functional = require("core.ui.functional")
local renderer = require("core.ui.renderer")

local M = {}
local Screen = {}

Screen.__index = Screen

function Screen:valid()
    return not self.closed
        and self.window:valid()
end

function Screen:get(key)
    if key == nil then
        return self.state
    end

    return self.state[key]
end

function Screen:set(key, value)
    if not self:valid() then
        return
    end

    self.state[key] = value

    self:render()
end

function Screen:update(values)
    if not self:valid() then
        return
    end

    for key, value in pairs(values) do
        self.state[key] = value
    end

    self:render()
end

function Screen:selected_id()
    return functional.selected(
        self.window,
        self.document,
        "ids"
    )
end

function Screen:selected_action()
    return functional.selected(
        self.window,
        self.document,
        "actions"
    )
end

function Screen:activate()
    local action = self:selected_action()

    if type(action) == "function" then
        action(self)
    end
end

function Screen:render()
    if not self:valid() then
        return
    end

    local selected = self:selected_id()
    local size = self.window:size()

    local document = functional.new(
        math.max(1, size.width - 2)
    )

    renderer.render(
        document,
        self.options.components,
        self
    )

    self.document = document

    functional.render(
        self.window,
        document,
        selected
    )
end

function Screen:map(key, callback)
    self.window:map(key, function()
        if self:valid() then
            callback(self)
        end
    end)
end

function Screen:bind()
    self:map("q", function(screen)
        screen:close()
    end)

    self:map("<Esc>", function(screen)
        screen:close()
    end)

    self:map("<CR>", function(screen)
        screen:activate()
    end)

    for key, callback in pairs(
        self.options.actions or {}
    ) do
        self:map(key, callback)
    end
end

function Screen:close()
    if self.closed then
        return
    end

    self.window:close()
end

function M.open(options)
    assert(type(options) == "table")
    assert(type(options.components) == "table"
        or type(options.components) == "function")

    functional.setup()

    local self = setmetatable({
        options = options,
        state = vim.deepcopy(options.state or {}),
        document = nil,
        closed = false,
    }, Screen)

    self.window = window.open({
        title = options.title or "GoVim",
        filetype = options.filetype or "govim-ui",
        width = options.width or 0.94,
        height = options.height or 0.90,
        border = options.border or "rounded",

        on_close = function()
            self.closed = true

            if options.on_close then
                options.on_close(self)
            end
        end,
    })

    local ok, err = pcall(function()
        self:bind()
        self:render()
    end)

    if not ok then
        self:close()
        error(err)
    end

    return self
end

return M
