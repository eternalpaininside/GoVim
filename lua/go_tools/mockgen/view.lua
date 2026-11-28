local M = {}

local config = require("go_tools.mockgen.config")

local namespace = vim.api.nvim_create_namespace(
    "go_mockgen_view"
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
            "GoMockgen_" .. name,
            { fg = color }
        )
    end
end

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, {
        title = "Mock Generator",
    })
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

local function valid(state)
    return state.window
        and vim.api.nvim_win_is_valid(state.window.win)
        and vim.api.nvim_buf_is_valid(state.window.buf)
end

local function render(state)
    if not valid(state) then
        return
    end

    local buf = state.window.buf
    local win = state.window.win

    local width = vim.api.nvim_win_get_width(win)

    local label_width = math.min(
        30,
        math.floor(width * 0.45)
    )

    local value_width = math.max(
        1,
        width - label_width - 6
    )

    local lines = {}
    local marks = {}

    local function add(text, color)
        table.insert(lines, text)

        if color then
            table.insert(marks, {
                row = #lines - 1,
                first = 0,
                last = #text,
                color = color,
            })
        end
    end

    local function separator()
        add(
            string.rep("─", math.max(1, width - 2)),
            "muted"
        )
    end

    add("  " .. state.title, "title")
    add("")

    for _, line in ipairs(state.header or {}) do
        add(
            "  " .. fit(line, width - 4),
            "muted"
        )
    end

    separator()

    state.first_row = #lines + 1

    for _, item in ipairs(state.schema) do
        local value = state.values[item.key]

        local prefix = "  "
            .. fit(item.label, label_width)
            .. "  "

        local text = prefix
            .. fit(format_value(value), value_width)

        add(text)

        table.insert(marks, {
            row = #lines - 1,
            first = 0,
            last = #prefix,
            color = "text",
        })

        table.insert(marks, {
            row = #lines - 1,
            first = #prefix,
            last = #text,
            color = value_color(value),
        })
    end

    if state.on_generate then
        add("")
        add("  Generate Mock", "green")

        state.action_row = #lines
    end

    add("")
    separator()

    if state.on_generate then
        add(
            "  Enter Edit · g Generate · q Close",
            "muted"
        )
    else
        add(
            "  Enter Edit · r Reset · R Reset all",
            "muted"
        )

        add("  q Close", "muted")
    end

    vim.bo[buf].modifiable = true

    vim.api.nvim_buf_set_lines(
        buf, 0, -1, false, lines
    )

    vim.api.nvim_buf_clear_namespace(
        buf, namespace, 0, -1
    )

    for _, mark in ipairs(marks) do
        if mark.last > mark.first then
            vim.api.nvim_buf_set_extmark(
                buf,
                namespace,
                mark.row,
                mark.first,
                {
                    end_col = mark.last,
                    hl_group = "GoMockgen_" .. mark.color,
                }
            )
        end
    end

    vim.bo[buf].modifiable = false

    local row

    if state.index > #state.schema then
        row = state.action_row
    else
        row = state.first_row + state.index - 1
    end

    vim.api.nvim_win_set_cursor(win, { row, 0 })
end

local function move(state, direction)
    local maximum = #state.schema

    if state.on_generate then
        maximum = maximum + 1
    end

    state.index = math.max(
        1,
        math.min(maximum, state.index + direction)
    )

    render(state)
end

local function update(state, item, value)
    if not config.validate(item, value) then
        notify("Invalid value", vim.log.levels.WARN)
        return
    end

    if state.on_change then
        local ok, err = state.on_change(
            item.key,
            value
        )

        if not ok then
            notify(err, vim.log.levels.ERROR)
            return
        end
    end

    state.values[item.key] = vim.deepcopy(value)

    render(state)
end

local function generate(state)
    if not state.on_generate then
        return
    end

    state.on_generate(
        vim.deepcopy(state.values),
        function()
            if valid(state) then
                state.window:close()
            end
        end
    )
end

local function edit(state)
    local item = state.schema[state.index]

    if not item then
        generate(state)
        return
    end

    local value = state.values[item.key]

    local function apply(new_value)
        update(state, item, new_value)
    end

    if item.kind == "boolean" then
        apply(not value)

    elseif item.kind == "enum" then
        vim.ui.select(item.values, {
            prompt = item.label,

            format_item = function(entry)
                return entry
                    .. (
                        entry == value
                            and " (active)"
                            or ""
                    )
            end,
        }, function(selected)
            if selected ~= nil then
                apply(selected)
            end
        end)

    elseif item.kind == "string" then
        vim.ui.input({
            prompt = item.label .. ": ",
            default = value,
        }, function(input)
            if input ~= nil then
                apply(input)
            end
        end)

    elseif item.kind == "array" then
        vim.ui.input({
            prompt = item.label .. " (JSON array): ",
            default = vim.json.encode(value),
        }, function(input)
            if input == nil then
                return
            end

            local ok, parsed = pcall(
                vim.json.decode,
                input
            )

            if not ok then
                notify(
                    "Invalid JSON",
                    vim.log.levels.WARN
                )

                return
            end

            apply(parsed)
        end)
    end
end

function M.open_form(options)
    define_highlights()

    local state = {
        title = options.title,
        header = options.header,
        schema = options.schema,
        values = vim.deepcopy(options.values),
        on_change = options.on_change,
        on_generate = options.on_generate,
        index = 1,
    }

    state.window = require("snacks").win({
        title = state.title,
        title_pos = "center",
        position = "float",

        width = 0.85,
        height = 0.85,

        border = "rounded",

        enter = true,
        minimal = true,

        wo = {
            number = false,
            relativenumber = false,
            cursorline = true,
            signcolumn = "no",
            foldcolumn = "0",
            wrap = false,
        },

        bo = {
            buftype = "nofile",
            bufhidden = "wipe",
            swapfile = false,
            filetype = "go-mockgen",
        },
    })

    local buf = state.window.buf

    local function map(key, callback)
        vim.keymap.set("n", key, callback, {
            buffer = buf,
            silent = true,
            nowait = true,
        })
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

    map("<CR>", function()
        edit(state)
    end)

    map("q", function()
        state.window:close()
    end)

    if state.on_generate then
        map("g", function()
            generate(state)
        end)
    end

    if options.on_reset then
        map("r", function()
            local item = state.schema[state.index]

            if not item then
                return
            end

            local values, err = options.on_reset(
                item.key
            )

            if not values then
                notify(err, vim.log.levels.ERROR)
                return
            end

            state.values = values

            render(state)
        end)
    end

    if options.on_reset_all then
        map("R", function()
            vim.ui.select({
                "Cancel",
                "Reset all settings",
            }, {
                prompt = "Reset Mock Generator settings?",
            }, function(choice)
                if choice ~= "Reset all settings" then
                    return
                end

                local values, err =
                    options.on_reset_all()

                if not values then
                    notify(err, vim.log.levels.ERROR)
                    return
                end

                state.values = values

                render(state)
            end)
        end)
    end

    render(state)
end

function M.open(options, callback)
    local values = vim.deepcopy(options)

    local schema = {
        {
            key = "destination",
            label = "Destination",
            kind = "string",
        },
        {
            key = "package",
            label = "Package",
            kind = "string",
        },
        {
            key = "mode",
            label = "Generation mode",
            kind = "enum",
            values = { "package", "source" },
        },
    }

    local header = {
        "Selected interfaces: " .. #options.entries,
    }

    for _, entry in ipairs(options.entries) do
        table.insert(
            header,
            entry.package .. "." .. entry.name
        )

        local key = "mock_name_" .. entry.name

        values[key] = options.mock_names[entry.name]
            or "Mock" .. entry.name

        table.insert(schema, {
            key = key,
            label = "Name: " .. entry.name,
            kind = "string",
        })
    end

    table.insert(
        header,
        "Source mode generates all interfaces in the file."
    )

    vim.list_extend(schema, {
        {
            key = "build_flags",
            label = "Build flags",
            kind = "string",
        },
        {
            key = "extra_args",
            label = "Extra arguments",
            kind = "array",
        },
        {
            key = "auto_open",
            label = "Auto open",
            kind = "boolean",
        },
        {
            key = "auto_format",
            label = "Auto format",
            kind = "boolean",
        },
        {
            key = "overwrite",
            label = "Overwrite",
            kind = "boolean",
        },
        {
            key = "autosave",
            label = "Autosave",
            kind = "boolean",
        },
    })

    M.open_form({
        title = "Generate Mock",
        header = header,
        schema = schema,
        values = values,

        on_generate = function(updated, close)
            for _, entry in ipairs(updated.entries) do
                local key = "mock_name_" .. entry.name

                updated.mock_names[entry.name] =
                    updated[key]

                updated[key] = nil
            end

            callback(updated, close)
        end,
    })
end

return M
