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

function M.group(name)
    return "GoVimV2_" .. name
end

function M.setup()
    local colors = M.colors

    local styles = {
        normal = {
            fg = colors.text,
            bg = colors.background,
        },
        border = {
            fg = colors.cyan,
            bg = colors.background,
        },
        title = {
            fg = colors.blue,
            bg = colors.background,
            bold = true,
        },
        heading = {
            fg = colors.blue,
            bold = true,
        },
        selected = {
            bg = colors.selected,
        },
        active = {
            fg = colors.blue,
            bold = true,
        },
        inactive = {
            fg = colors.muted,
        },
        separator = {
            fg = colors.border,
        },
        footer = {
            fg = colors.muted,
            bg = colors.background,
        },
    }

    for name, color in pairs(colors) do
        if not styles[name] then
            styles[name] = {
                fg = color,
            }
        end
    end

    for name, style in pairs(styles) do
        vim.api.nvim_set_hl(
            0,
            M.group(name),
            style
        )
    end
end

return M
