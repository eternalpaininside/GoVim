local M = {}

local screen = require("core.ui_v2.screen")

function M.open(options)
    assert(
        type(options) == "table",
        "Settings options are required"
    )

    return screen.open({
        title = options.title or "Settings",
        filetype = "govim-settings",

        width = options.width or 0.90,
        height = options.height or 0.85,

        footer = "Tab Switch | Enter Edit"
            .. " | r Reset | R Reset category"
            .. " | X Reset all | q Close",

        components = {
            {
                type = "settings",
                id = "settings",

                categories = options.categories,
                defaults = options.defaults,
                adapter = options.adapter,

                active = options.active,
                numbered = true,
            },
        },
    })
end

return M
