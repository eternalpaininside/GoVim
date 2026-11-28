local M = {}

local config = require("go_tools.statistics.config")
local view = require("go_tools.mockgen.view")

function M.open()
    view.open_form({
        title = "Project Statistics Settings",

        header = {
            "Global configuration",
            config.get_path(),
        },

        schema = config.schema,
        values = config.get(),

        on_change = function(key, value)
            return config.set(key, value)
        end,

        on_reset = function(key)
            local ok, err = config.reset(key)

            if not ok then
                return nil, err
            end

            return config.get()
        end,

        on_reset_all = function()
            local ok, err = config.reset_all()

            if not ok then
                return nil, err
            end

            return config.get()
        end,
    })
end

return M
