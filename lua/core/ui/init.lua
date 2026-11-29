local screen = require("core.ui.screen")
local renderer = require("core.ui.renderer")

local M = {}

function M.open(options)
    return screen.open(options)
end

function M.register_component(name, render)
    renderer.register(name, render)
end

return M
