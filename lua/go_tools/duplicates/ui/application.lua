local M = {}

local ui = require("core.ui_v2")

local overview = require("go_tools.duplicates.ui.overview")
local browser = require("go_tools.duplicates.ui.browser")

function M.open(result)
    if not result then
        vim.notify(
            "No duplicate analysis results",
            vim.log.levels.WARN
        )
        return
    end

    return ui.application({
        title = "Duplicate Detection V2",
        filetype = "go-duplicates",

        width = 0.95,
        height = 0.90,

        active = "overview",

        context = {
            root = result.root,
            source_win = vim.api.nvim_get_current_win(),
        },

        tabs = {
            overview.tab(result),
            browser.tab(result, "groups", "Groups"),
            browser.tab(result, "files", "Files"),
            browser.tab(result, "packages", "Packages"),
        },
    })
end

function M.test()
    local duplicates = require("go_tools.duplicates")

    duplicates.refresh(nil, function(result, err)
        if not result then
            vim.notify(tostring(err), vim.log.levels.ERROR)
            return
        end

        vim.schedule(function()
            M.open(result)
        end)
    end)
end

return M
