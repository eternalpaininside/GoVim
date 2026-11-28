local M = {}

local config = require("coverage.config")

local namespace = vim.api.nvim_create_namespace(
    "go_coverage_config"
)

local colors = {
    title = "#7aa2f7",
    text = "#c0caf5",
    muted = "#565f89",
    green = "#9ece6a",
    yellow = "#e0af68",
    red = "#f7768e",
}

local function define_highlights()
    for name, color in pairs(colors) do
        vim.api.nvim_set_hl(
            0,
            "GoCoverageConfig_" .. name,
            { fg = color }
        )
    end

    vim.api.nvim_set_hl(
        0,
        "GoCoverageConfig_selected",
        { bg = "#292e42" }
    )
end

local function notify(message, level)
    vim.notify(
        message,
        level or vim.log.levels.INFO,
        { title = "Coverage Settings" }
    )
end

local function fit(value, width)
    local text = tostring(value)

    if width <= 0 then
        return ""
    end

    if vim.fn.strdisplaywidth(text) > width then
        while vim.fn.strdisplaywidth(text) >= width do
            text = vim.fn.strcharpart(
                text,
                0,
                vim.fn.strchars(text) - 1
            )
        end

        text = text .. "…"
    end

    return text .. string.rep(
        " ",
        math.max(
            0,
            width - vim.fn.strdisplaywidth(text)
        )
    )
end

local function format_value(value)
    if type(value) == "boolean" then
        return value and "ON" or "OFF"
    end

    if type(value) == "table" then
        return vim.json.encode(value)
    end

    if value == "" then
        return "None"
    end

    return tostring(value)
end

local function value_color(value)
    if type(value) == "boolean" then
        return value and "green" or "red"
    end

    if value == "" then
        return "muted"
    end

    return "title"
end

local function get_section(state)
    return config.schema[state.category]
end

local function get_option(state)
    return get_section(state).options[state.option]
end

local function valid(state)
    return state.window
        and state.window.buf
        and state.window.win
        and vim.api.nvim_buf_is_valid(
            state.window.buf
        )
        and vim.api.nvim_win_is_valid(
            state.window.win
        )
end

local function render(state)
    if not valid(state) then
        return
    end

    local buf = state.window.buf
    local win = state.window.win

    local width = vim.api.nvim_win_get_width(win)

    local sidebar_width = math.min(
        22,
        math.max(15, math.floor(width * 0.28))
    )

    local content_width = math.max(
        10,
        width - sidebar_width - 5
    )

    local label_width = math.min(
        27,
        math.floor(content_width * 0.58)
    )

    local value_width = math.max(
        1,
        content_width - label_width - 2
    )

    local lines = {}
    local marks = {}

    local function add(text, color)
        table.insert(lines, text)

        if color then
            table.insert(marks, {
                row = #lines - 1,
                start_col = 0,
                end_col = #text,
                color = color,
            })
        end
    end

    local function hl(row, first, last, color)
        if last <= first then
            return
        end

        table.insert(marks, {
            row = row,
            start_col = first,
            end_col = last,
            color = color,
        })
    end

    local function separator()
        add(
            string.rep(
                "─",
                math.max(1, width - 2)
            ),
            "muted"
        )
    end

    add("  Coverage Settings", "title")

    add(
        "  Global configuration"
            .. " · Changes saved automatically",
        "muted"
    )

    add("")
    separator()

    add(
        fit("  CATEGORIES", sidebar_width)
            .. "│ "
            .. "SETTING / VALUE",
        "muted"
    )

    separator()

    local section = get_section(state)

    local rows = math.max(
        #config.schema,
        #section.options
    )

    local first_row = #lines

    for index = 1, rows do
        local category = config.schema[index]
        local item = section.options[index]

        local left = ""

        if category then
            local marker = index == state.category
                and "› "
                or "  "

            left = marker .. category.label
        end

        left = fit(left, sidebar_width)

        local prefix = left .. "│ "

        local text = prefix

        local label
        local formatted
        local value

        if item then
            value = config.get(
                section.key,
                item.key
            )

            label = fit(
                item.label,
                label_width
            )

            formatted = fit(
                format_value(value),
                value_width
            )

            text = prefix
                .. label
                .. "  "
                .. formatted
        end

        add(text)

        local row = #lines - 1

        if category then
            hl(
                row,
                0,
                #left,
                index == state.category
                    and "title"
                    or "text"
            )
        end

        if item then
            hl(
                row,
                #prefix,
                #prefix + #label,
                "text"
            )

            local value_start =
                #prefix + #label + 2

            hl(
                row,
                value_start,
                value_start + #formatted,
                value_color(value)
            )
        end
    end

    add("")
    separator()

    local item = get_option(state)

    if item then
        local default = config.defaults()

        add(
            "  Default: "
                .. format_value(
                    default[section.key][item.key]
                ),
            "muted"
        )
    end

    add(
        "  Focus: "
            .. (
                state.focus == "categories"
                    and "Categories"
                    or "Settings"
            ),
        "title"
    )

    add("")

    add(
        "  Tab Switch · Enter Edit · j/k Move",
        "muted"
    )

    add(
        "  r Reset · R Reset all · q Close",
        "muted"
    )

    vim.bo[buf].modifiable = true

    vim.api.nvim_buf_set_lines(
        buf,
        0,
        -1,
        false,
        lines
    )

    vim.api.nvim_buf_clear_namespace(
        buf,
        namespace,
        0,
        -1
    )

    for _, mark in ipairs(marks) do
        vim.api.nvim_buf_set_extmark(
            buf,
            namespace,
            mark.row,
            mark.start_col,
            {
                end_col = mark.end_col,

                hl_group =
                    "GoCoverageConfig_"
                    .. mark.color,

                priority = 20,
            }
        )
    end

    local selected = state.focus == "categories"
        and state.category
        or state.option

    local selected_row =
        first_row + selected - 1

    local selected_line =
        lines[selected_row + 1]

    local start_col
    local end_col

    if state.focus == "categories" then
        start_col = 0

        end_col = #fit(
            "› " .. section.label,
            sidebar_width
        )
    else
        local left = ""

        local category = config.schema[selected]

        if category then
            left = (
                selected == state.category
                    and "› "
                    or "  "
            ) .. category.label
        end

        start_col = #(
            fit(left, sidebar_width) .. "│ "
        )

        end_col = #selected_line
    end

    if end_col > start_col then
        vim.api.nvim_buf_set_extmark(
            buf,
            namespace,
            selected_row,
            start_col,
            {
                end_col = end_col,
                hl_group = "GoCoverageConfig_selected",
                hl_mode = "combine",
                priority = 10,
            }
        )
    end

    vim.bo[buf].modifiable = false

    vim.api.nvim_win_set_cursor(
        win,
        {
            selected_row + 1,
            start_col,
        }
    )
end

local function move(state, direction)
    if state.focus == "categories" then
        state.category = math.max(
            1,
            math.min(
                #config.schema,
                state.category + direction
            )
        )

        state.option = 1
    else
        local section = get_section(state)

        state.option = math.max(
            1,
            math.min(
                #section.options,
                state.option + direction
            )
        )
    end

    render(state)
end

local function switch_focus(state)
    state.focus = state.focus == "categories"
        and "settings"
        or "categories"

    render(state)
end

local function set_value(state, section, key, value)
    local ok, err = config.set(
        section,
        key,
        value
    )

    if not ok then
        notify(err, vim.log.levels.WARN)
        return
    end

    render(state)
end

local function edit(state)
    if state.focus == "categories" then
        switch_focus(state)
        return
    end

    local section = get_section(state)
    local item = get_option(state)

    if not item then
        return
    end

    local value = config.get(
        section.key,
        item.key
    )

    local function update(new_value)
        set_value(
            state,
            section.key,
            item.key,
            new_value
        )
    end

    if item.kind == "boolean" then
        update(not value)

    elseif item.kind == "enum" then
        vim.ui.select(
            item.values,
            {
                prompt = item.label,

                format_item = function(entry)
                    return entry
                        .. (
                            entry == value
                                and " (active)"
                                or ""
                        )
                end,
            },
            function(selected)
                if selected ~= nil then
                    update(selected)
                end
            end
        )

    elseif item.kind == "number" then
        vim.ui.input(
            {
                prompt = string.format(
                    "%s [%d-%d]: ",
                    item.label,
                    item.min,
                    item.max
                ),

                default = tostring(value),
            },
            function(input)
                if input == nil then
                    return
                end

                local parsed = tonumber(input)

                if not parsed then
                    notify(
                        "Invalid number",
                        vim.log.levels.WARN
                    )

                    return
                end

                update(parsed)
            end
        )

    elseif item.kind == "string" then
        vim.ui.input(
            {
                prompt = item.label .. ": ",
                default = value,
            },
            function(input)
                if input ~= nil then
                    update(input)
                end
            end
        )

    elseif item.kind == "array" then
        vim.ui.input(
            {
                prompt = item.label .. " (JSON array): ",
                default = vim.json.encode(value),
            },
            function(input)
                if input == nil then
                    return
                end

                local ok, parsed = pcall(
                    vim.json.decode,
                    input
                )

                if not ok then
                    notify(
                        "Invalid JSON array",
                        vim.log.levels.WARN
                    )

                    return
                end

                update(parsed)
            end
        )
    end
end

local function reset(state)
    if state.focus ~= "settings" then
        return
    end

    local section = get_section(state)
    local item = get_option(state)

    if not item then
        return
    end

    local ok, err = config.reset(
        section.key,
        item.key
    )

    if not ok then
        notify(err, vim.log.levels.WARN)
        return
    end

    render(state)
end

local function reset_all(state)
    vim.ui.select(
        {
            "Cancel",
            "Reset all settings",
        },
        {
            prompt = "Reset Coverage configuration?",
        },
        function(choice)
            if choice ~= "Reset all settings" then
                return
            end

            local ok, err = config.reset_all()

            if not ok then
                notify(err, vim.log.levels.ERROR)
                return
            end

            render(state)

            notify("Coverage settings reset")
        end
    )
end

function M.open()
    define_highlights()

    local state = {
        category = 1,
        option = 1,
        focus = "categories",
    }

    state.window = require("snacks").win({
        title = "Coverage Settings",
        title_pos = "center",

        position = "float",

        width = 0.85,
        height = 0.75,

        border = "rounded",

        enter = true,
        minimal = true,

        wo = {
            number = false,
            relativenumber = false,
            cursorline = false,
            signcolumn = "no",
            foldcolumn = "0",
            wrap = false,
        },

        bo = {
            buftype = "nofile",
            bufhidden = "wipe",
            swapfile = false,
            filetype = "go-coverage-config",
        },
    })

    local buf = state.window.buf

    local function map(key, callback)
        vim.keymap.set(
            "n",
            key,
            callback,
            {
                buffer = buf,
                silent = true,
                nowait = true,
            }
        )
    end

    map("j", function()
        move(state, 1)
    end)

    map("k", function()
        move(state, -1)
    end)

    map("<Down>", function()
        move(state, 1)
    end)

    map("<Up>", function()
        move(state, -1)
    end)

    map("<Tab>", function()
        switch_focus(state)
    end)

    map("<S-Tab>", function()
        switch_focus(state)
    end)

    map("<Right>", function()
        state.focus = "settings"
        render(state)
    end)

    map("<Left>", function()
        state.focus = "categories"
        render(state)
    end)

    map("<CR>", function()
        edit(state)
    end)

    map("r", function()
        reset(state)
    end)

    map("R", function()
        reset_all(state)
    end)

    map("q", function()
        state.window:close()
    end)

    render(state)
end

return M
