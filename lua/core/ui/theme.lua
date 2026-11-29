local M = {}

M.colors = {
    background = "#1a1b26",
    surface = "#24283b",
    selected = "#292e42",
    border = "#414868",

    text = "#c0caf5",
    muted = "#565f89",

    blue = "#7aa2f7",
    cyan = "#7dcfff",
    green = "#9ece6a",
    yellow = "#e0af68",
    red = "#f7768e",
    purple = "#bb9af7",
}

local prefix = "GoVimUI_"

function M.group(name)
    return prefix .. name
end

function M.setup()
    local colors = M.colors

    for name, color in pairs(colors) do
        vim.api.nvim_set_hl(
            0,
            M.group(name),
            { fg = color }
        )
    end

    local groups = {
        normal = {
            fg = colors.text,
            bg = colors.background,
        },

        title = {
            fg = colors.blue,
            bold = true,
        },

        heading = {
            fg = colors.text,
            bold = true,
        },

        description = {
            fg = colors.muted,
        },

        selection = {
            bg = colors.selected,
        },

        active = {
            fg = colors.blue,
            bg = colors.selected,
            bold = true,
        },

        inactive = {
            fg = colors.text,
        },

        modified = {
            fg = colors.yellow,
            bold = true,
        },

        enabled = {
            fg = colors.green,
            bold = true,
        },

        disabled = {
            fg = colors.red,
            bold = true,
        },

        separator = {
            fg = colors.border,
        },

        footer = {
            fg = colors.muted,
        },

        float_border = {
            fg = colors.cyan,
            bg = colors.background,
        },

        float_title = {
            fg = colors.blue,
            bg = colors.background,
            bold = true,
        },
    }

    for name, options in pairs(groups) do
        vim.api.nvim_set_hl(
            0,
            M.group(name),
            options
        )
    end
end

return M
