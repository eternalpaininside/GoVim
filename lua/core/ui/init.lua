local screen = require("core.ui.screen")
local renderer = require("core.ui.renderer")

local M = {}

function M.open(options)
    if options.template == "choice" then
        return require("core.ui.choice").open(options)
    elseif options.template == "diff" then
        return require("core.ui.diff").open(options)
    elseif options.template == "settings" then
        return require("core.ui.settings").open(options.settings)
    elseif options.template == "form" then
        return require("core.ui.form").open(options)
    end
    return screen.open(require("core.ui.templates").expand(options))
end

for _, name in ipairs({ "report", "explorer", "history", "collection" }) do
    M[name] = function(options) return require("core.ui." .. name).open(options) end
end
function M.form(options) return require("core.ui.form").open(options) end
function M.settings(options) return require("core.ui.settings").open(options) end
function M.diff(options) return require("core.ui.diff").open(options) end
function M.raw(options)
    return require("core.ui.report").open(require("core.ui.templates").expand(vim.tbl_extend("force", {}, options, { template = "raw" })))
end
function M.process(options) return require("core.ui.process").run(options) end
function M.source(options) return require("core.ui.source").open(options, assert(options.screen)) end
function M.choice(options) return require("core.ui.choice").open(options) end

for _, name in ipairs({ "select", "input", "picker", "terminal" }) do
    M[name] = function(options) return require("core.ui.native")[name](options) end
end

-- Compose reusable components into a document built by an existing presenter.
function M.compose(document, components, state)
    renderer.render(document, components, { state = state or {}, component_states = {} })
end

function M.register_component(name, render)
    renderer.register(name, render)
end

return M
