local M = {}

function M.components()
    return {
        { type = "space" },
        { type = "space" },

        {
            type = "heading",
            text = "NO PROFILE LOADED",
        },
        {
            type = "text",
            text = "  Open History to load a saved profile.",
            color = "muted",
            selectable = true,
        },

        { type = "space" },

        {
            type = "text",
            text = "  H Open History",
            color = "cyan",
            selectable = true,
        },
    }
end

return M
