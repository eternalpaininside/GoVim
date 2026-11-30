
local M = {}

local history = require("coverage.history")

local namespace = vim.api.nvim_create_namespace(
    "go_coverage_history"
)

local colors = {
    title = "#7aa2f7",
    text = "#c0caf5",
    muted = "#565f89",
    green = "#9ece6a",
    yellow = "#e0af68",
    red = "#f7768e",
}

local sort_modes = {
    { name = "Newest first", value = "newest" },
    { name = "Oldest first", value = "oldest" },
    { name = "Highest coverage", value = "highest" },
    { name = "Lowest coverage", value = "lowest" },
    { name = "Name", value = "name" },
}

local filter_modes = {
    { name = "All", value = "all" },
    { name = "Project", value = "project" },
    { name = "Package", value = "package" },
    { name = "Named snapshots", value = "named" },
}

local function define_highlights()
    for name, color in pairs(colors) do
        vim.api.nvim_set_hl(
            0,
            "GoCoverageHistory_" .. name,
            { fg = color }
        )
    end
end

local function notify(message, level)
    vim.notify(
        message,
        level or vim.log.levels.INFO,
        { title = "Coverage History" }
    )
end

local function fit(text, width)
    local result = ""

    for i = 0, vim.fn.strchars(text) - 1 do
        local char = vim.fn.strcharpart(
            text, i, 1
        )

        if vim.fn.strdisplaywidth(
            result .. char
        ) > width then
            break
        end

        result = result .. char
    end

    if result ~= text and width > 1 then
        while vim.fn.strdisplaywidth(result)
            >= width do

            result = vim.fn.strcharpart(
                result,
                0,
                vim.fn.strchars(result) - 1
            )
        end

        result = result .. "…"
    end

    return result .. string.rep(
        " ",
        math.max(
            0,
            width - vim.fn.strdisplaywidth(result)
        )
    )
end

local function get_name(entry)
    if entry.name and entry.name ~= "" then
        return entry.name
    end

    return os.date(
        "%d.%m.%Y %H:%M:%S",
        entry.created_at
    )
end

local function coverage_color(stats)
    if stats.statements == 0 then
        return "muted"
    elseif stats.percent >= 80 then
        return "green"
    elseif stats.percent >= 50 then
        return "yellow"
    end

    return "red"
end

local function format_percent(stats)
    if stats.statements == 0 then
        return "N/A"
    end

    return string.format(
        "%.1f%%",
        stats.percent
    )
end

local function mode_name(modes, value)
    for _, mode in ipairs(modes) do
        if mode.value == value then
            return mode.name
        end
    end

    return value
end

local function matches_filter(entry, filter)
    if filter == "all" then
        return true
    elseif filter == "named" then
        return entry.name
            and entry.name ~= ""
    end

    return entry.scope == filter
end

local function scope_key(entry)
    if entry.scope == "package" then
        return "package:" .. (entry.cwd or "")
    end

    return entry.scope or "project"
end

local function calculate_deltas(entries)
    local deltas = {}
    local previous = {}

    for i = #entries, 1, -1 do
        local entry = entries[i]
        local key = scope_key(entry)
        local older = previous[key]

        if older
            and older.stats.statements > 0
            and entry.stats.statements > 0 then

            deltas[entry.id] =
                entry.stats.percent
                - older.stats.percent
        end

        previous[key] = entry
    end

    return deltas
end

local function get_entries(state)
    local entries = {}

    for _, entry in ipairs(state.entries) do
        if matches_filter(entry, state.filter) then
            table.insert(entries, entry)
        end
    end

    table.sort(entries, function(a, b)
        if state.sort == "oldest" then
            if a.saved_at ~= b.saved_at then
                return a.saved_at < b.saved_at
            end

            return a.id < b.id

        elseif state.sort == "highest" then
            if a.stats.percent ~= b.stats.percent then
                return a.stats.percent
                    > b.stats.percent
            end

        elseif state.sort == "lowest" then
            if a.stats.percent ~= b.stats.percent then
                return a.stats.percent
                    < b.stats.percent
            end

        elseif state.sort == "name" then
            if get_name(a) ~= get_name(b) then
                return get_name(a) < get_name(b)
            end
        end

        if a.saved_at ~= b.saved_at then
            return a.saved_at > b.saved_at
        end

        return a.id > b.id
    end)

    return entries
end

local function get_best(entries)
    local best

    for _, entry in ipairs(entries) do
        if entry.scope == "project"
            and entry.stats.statements > 0 then

            if not best
                or entry.stats.percent
                    > best.stats.percent then

                best = entry
            end
        end
    end

    return best
end

local function get_latest(entries)
    for _, entry in ipairs(entries) do
        if entry.scope == "project" then
            return entry
        end
    end
end

local function render(state)
    local window = state.window
    local buf = window.buf
    local win = window.win

    if not vim.api.nvim_buf_is_valid(buf)
        or not vim.api.nvim_win_is_valid(win) then
        return
    end

    local width = vim.api.nvim_win_get_width(win)

    local name_width = math.max(
        12,
        width - 58
    )

    local lines = {}
    local highlights = {}
    local row_map = {}

    local function add(text, color)
        table.insert(lines, text)

        if color then
            table.insert(highlights, {
                row = #lines - 1,
                start_col = 0,
                end_col = #text,
                color = color,
            })
        end

        return #lines
    end

    local function hl(row, start_col, end_col, color)
        table.insert(highlights, {
            row = row - 1,
            start_col = start_col,
            end_col = end_col,
            color = color,
        })
    end

    local function separator()
        add(
            string.rep(
                "─",
                math.max(1, width - 4)
            ),
            "muted"
        )
    end

    local latest = get_latest(state.entries)
    local best = get_best(state.entries)

    add("")
    add("  COVERAGE HISTORY", "title")

    add(
        "  Project: "
            .. vim.fs.basename(state.root),
        "text"
    )

    add("")

    add(string.format(
        "  Snapshots: %d",
        #state.entries
    ), "text")

    add(
        "  Latest project coverage: "
            .. (
                latest
                and format_percent(latest.stats)
                or "N/A"
            ),
        latest
            and coverage_color(latest.stats)
            or "muted"
    )

    add(
        "  Best project coverage: "
            .. (
                best
                and format_percent(best.stats)
                or "N/A"
            ),
        best
            and coverage_color(best.stats)
            or "muted"
    )

    add("")
    separator()

    add(
        "  Sort: "
            .. mode_name(sort_modes, state.sort)
            .. "    Filter: "
            .. mode_name(filter_modes, state.filter),
        "muted"
    )

    add("")

    add(
        "  "
            .. fit("SNAPSHOT", name_width)
            .. string.format(
                "%10s %10s %10s %10s %10s",
                "SCOPE",
                "STMTS",
                "COVERED",
                "COVERAGE",
                "DELTA"
            ),
        "title"
    )

    separator()

    local entries = get_entries(state)

    local deltas = calculate_deltas(
        state.entries
    )

    local active = require(
        "coverage"
    ).get_result(state.root)

    local first_row = #lines + 1

    for _, entry in ipairs(entries) do
        local stats = entry.stats

        local is_active = active
            and active.history_id == entry.id

        local marker = is_active and "● " or "  "

        local name = marker .. get_name(entry)

        local prefix = "  "
            .. fit(name, name_width)

        local scope = string.format(
            "%10s",
            entry.scope or "project"
        )

        local statements = string.format(
            " %10d",
            stats.statements
        )

        local covered = string.format(
            " %10d",
            stats.covered
        )

        local percent = string.format(
            " %10s",
            format_percent(stats)
        )

        local delta = deltas[entry.id]

        local delta_text = "N/A"
        local delta_color = "muted"

        if delta ~= nil then
            delta_text = string.format(
                "%+.1f pp",
                delta
            )

            if delta > 0.0001 then
                delta_color = "green"
            elseif delta < -0.0001 then
                delta_color = "red"
            end
        end

        local delta_column = string.format(
            " %10s",
            delta_text
        )

        local text = prefix
            .. scope
            .. statements
            .. covered
            .. percent
            .. delta_column

        local row = add(text)

        row_map[row] = entry

        if is_active then
            hl(
                row,
                2,
                2 + #"●",
                "green"
            )
        end

        local offset = #prefix
            + #scope
            + #statements

        hl(
            row,
            offset,
            offset + #covered,
            "green"
        )

        offset = offset + #covered

        hl(
            row,
            offset,
            offset + #percent,
            coverage_color(stats)
        )

        offset = offset + #percent

        hl(
            row,
            offset,
            #text,
            delta_color
        )
    end

    if #entries == 0 then
        add(
            "  No coverage snapshots",
            "muted"
        )
    end

    add("")
    separator()

    add(
        "  Enter: Open   a: Activate   n: Rename   d: Delete",
        "muted"
    )

    add(
        "  D: Clear      s: Sort       f: Filter   q: Close",
        "muted"
    )

    add("")

    vim.bo[buf].modifiable = true

    vim.api.nvim_buf_set_lines(
        buf, 0, -1, false, lines
    )

    vim.api.nvim_buf_clear_namespace(
        buf, namespace, 0, -1
    )

    for _, item in ipairs(highlights) do
        vim.api.nvim_buf_set_extmark(
            buf,
            namespace,
            item.row,
            item.start_col,
            {
                end_col = item.end_col,
                hl_group = "GoCoverageHistory_"
                    .. item.color,
            }
        )
    end

    vim.bo[buf].modifiable = false

    state.row_map = row_map
    state.first_row = first_row

    state.last_row = first_row
        + math.max(0, #entries - 1)

    local cursor = math.max(
        state.first_row,
        math.min(
            state.cursor or state.first_row,
            state.last_row
        )
    )

    vim.api.nvim_win_set_cursor(
        win,
        { cursor, 0 }
    )
end

local function get_selected(state)
    local row = vim.api.nvim_win_get_cursor(
        state.window.win
    )[1]

    return state.row_map[row]
end

local function refresh(state)
    if not vim.api.nvim_win_is_valid(
        state.window.win
    ) then
        return
    end

    state.cursor = vim.api.nvim_win_get_cursor(
        state.window.win
    )[1]

    state.entries = history.list(state.root)

    render(state)
end

local function close(state)
    state.window:close()

    if vim.api.nvim_win_is_valid(
        state.source_win
    ) then
        vim.api.nvim_set_current_win(
            state.source_win
        )
    end
end

local function open_entry(state)
    local entry = get_selected(state)

    if not entry then
        return
    end

    close(state)

    require("coverage").open_history_entry(
        entry
    )
end

local function activate_entry(state)
    local entry = get_selected(state)

    if not entry then
        return
    end

    local ok = require(
        "coverage"
    ).activate_history_entry(entry)

    if ok then
        refresh(state)
    end
end

local function rename_entry(state)
    local entry = get_selected(state)

    if not entry then
        return
    end

    vim.ui.input({
        prompt = "Snapshot name: ",
        default = entry.name or "",
    }, function(name)
        if name == nil then
            return
        end

        local ok, err = history.rename(
            entry,
            name
        )

        if not ok then
            notify(err, vim.log.levels.ERROR)
            return
        end

        refresh(state)
    end)
end

local function delete_entry(state)
    local entry = get_selected(state)

    if not entry then
        return
    end

    vim.ui.select(
        { "Cancel", "Delete" },
        {
            prompt = "Delete "
                .. get_name(entry)
                .. "?",
        },
        function(choice)
            if choice ~= "Delete" then
                return
            end

            local ok = require(
                "coverage"
            ).delete_history_entry(entry)

            if ok then
                refresh(state)
            end
        end
    )
end

local function delete_all(state)
    vim.ui.select(
        { "Cancel", "Delete all" },
        {
            prompt = "Delete all coverage snapshots?",
        },
        function(choice)
            if choice ~= "Delete all" then
                return
            end

            require("coverage").clear_history(
                state.root
            )

            refresh(state)
        end
    )
end

local function select_mode(state, field, modes)
    vim.ui.select(modes, {
        prompt = field == "sort"
            and "Sort history"
            or "Filter history",

        format_item = function(item)
            return item.name
                .. (
                    state[field] == item.value
                    and " (active)"
                    or ""
                )
        end,
    }, function(item)
        if not item then
            return
        end

        state[field] = item.value
        state.cursor = nil

        render(state)
    end)
end

local function move(state, direction)
    local win = state.window.win

    local row = vim.api.nvim_win_get_cursor(
        win
    )[1]

    row = math.max(
        state.first_row,
        math.min(
            row + direction,
            state.last_row
        )
    )

    vim.api.nvim_win_set_cursor(
        win,
        { row, 0 }
    )
end

function M.open(root)
    if not root then
        notify(
            "Go module not found",
            vim.log.levels.WARN
        )
        return
    end

    define_highlights()

    local state = {
        root = root,

        entries = history.list(root),

        sort = "newest",
        filter = "all",

        row_map = {},

        source_win = vim.api.nvim_get_current_win(),
    }

    local window = require("snacks").win({
        title = " Coverage History ",
        title_pos = "center",

        position = "float",

        width = 0.95,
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
            filetype = "go-coverage-history",
        },
    })

    state.window = window

    render(state)

    local function map(key, callback, desc)
        vim.keymap.set("n", key, callback, {
            buffer = window.buf,
            silent = true,
            nowait = true,
            desc = desc,
        })
    end

    map("<CR>", function()
        open_entry(state)
    end, "Open coverage snapshot")

    map("a", function()
        activate_entry(state)
    end, "Activate coverage snapshot")

    map("n", function()
        rename_entry(state)
    end, "Rename coverage snapshot")

    map("d", function()
        delete_entry(state)
    end, "Delete coverage snapshot")

    map("D", function()
        delete_all(state)
    end, "Clear coverage history")

    map("s", function()
        select_mode(state, "sort", sort_modes)
    end, "Sort coverage history")

    map("f", function()
        select_mode(state, "filter", filter_modes)
    end, "Filter coverage history")

    map("j", function()
        move(state, 1)
    end, "Next snapshot")

    map("k", function()
        move(state, -1)
    end, "Previous snapshot")

    map("<Down>", function()
        move(state, 1)
    end, "Next snapshot")

    map("<Up>", function()
        move(state, -1)
    end, "Previous snapshot")
end

return M

