
local M = {}

local comparison = require("coverage.comparison")
local history = require("coverage.history")

local namespace = vim.api.nvim_create_namespace(
    "go_coverage_comparison"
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
    { name = "Name", value = "name" },
    { name = "Largest improvement", value = "improved" },
    { name = "Largest regression", value = "regressed" },
    { name = "Largest change", value = "absolute" },
    { name = "Candidate descending", value = "highest" },
    { name = "Candidate ascending", value = "lowest" },
}

local filter_modes = {
    { name = "All", value = "all" },
    { name = "Changed", value = "changed" },
    { name = "Improved", value = "improved" },
    { name = "Regressed", value = "regressed" },
    { name = "Added", value = "added" },
    { name = "Removed", value = "removed" },
    { name = "Unchanged", value = "unchanged" },
    { name = "Unavailable", value = "unavailable" },
}

local metrics = {
    { name = "Coverage", value = "percent" },
    { name = "Statements", value = "statements" },
    { name = "Covered statements", value = "covered" },
    { name = "Uncovered statements", value = "uncovered" },
}

local function define_highlights()
    for name, color in pairs(colors) do
        vim.api.nvim_set_hl(
            0,
            "GoCoverageComparison_" .. name,
            { fg = color }
        )
    end
end

local function notify(message, level)
    vim.notify(
        message,
        level or vim.log.levels.INFO,
        { title = "Coverage Comparison" }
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

local function mode_name(modes, value)
    for _, mode in ipairs(modes) do
        if mode.value == value then
            return mode.name
        end
    end

    return value
end

local function snapshot_name(entry)
    if entry.name and entry.name ~= "" then
        return entry.name
    end

    return os.date(
        "%d.%m.%Y %H:%M:%S",
        entry.created_at
    )
end

local function get_value(stats, metric)
    if not stats then
        return nil
    end

    if metric == "percent"
        and stats.statements == 0 then

        return nil
    end

    return stats[metric]
end

local function get_delta(node, metric)
    local old = get_value(
        node.stats.old,
        metric
    )

    local new = get_value(
        node.stats.new,
        metric
    )

    if old == nil or new == nil then
        return nil
    end

    return new - old
end

local function format_value(value, metric)
    if value == nil then
        return "N/A"
    end

    if metric == "percent" then
        return string.format("%.2f%%", value)
    end

    return tostring(value)
end

local function format_delta(value, metric)
    if value == nil then
        return "N/A"
    end

    if math.abs(value) < 0.000001 then
        value = 0
    end

    if metric == "percent" then
        return string.format(
            "%+.2f pp",
            value
        )
    end

    return string.format("%+d", value)
end

local function delta_color(delta, metric)
    if delta == nil
        or math.abs(delta) < 0.000001 then

        return "muted"
    end

    if metric == "statements" then
        return "text"
    end

    if metric == "uncovered" then
        return delta < 0
            and "green"
            or "red"
    end

    return delta > 0
        and "green"
        or "red"
end

local function metric_change(node, metric)
    local delta = get_delta(node, metric)

    if delta == nil then
        return nil
    end

    if metric == "uncovered" then
        return -delta
    end

    return delta
end

local function matches_filter(node, state)
    local filter = state.filter

    if filter == "all" then
        return true
    end

    if filter == "added"
        or filter == "removed" then

        return node.status == filter
    end

    if filter == "changed" then
        return node.status ~= "unchanged"
            and node.status ~= "unavailable"
    end

    if filter == "unchanged" then
        return node.status == "unchanged"
    end

    if filter == "unavailable" then
        return node.status == "unavailable"
            or node.children_unavailable
    end

    if node.ambiguous then
        return false
    end

    local delta = metric_change(
        node,
        state.metric
    )

    if delta == nil then
        return false
    end

    if state.metric == "statements" then
        return false
    end

    if filter == "improved" then
        return delta > 0.000001
    elseif filter == "regressed" then
        return delta < -0.000001
    end

    return false
end

local function get_entries(state)
    local entries = {}

    for _, node in ipairs(state.node.children) do
        if matches_filter(node, state) then
            table.insert(entries, node)
        end
    end

    table.sort(entries, function(a, b)
        local ad = metric_change(
            a, state.metric
        )

        local bd = metric_change(
            b, state.metric
        )

        local av = get_value(
            a.stats.new,
            state.metric
        )

        local bv = get_value(
            b.stats.new,
            state.metric
        )

        local x, y

        if state.sort == "improved" then
            x = ad or -math.huge
            y = bd or -math.huge

        elseif state.sort == "regressed" then
            x = ad and -ad or -math.huge
            y = bd and -bd or -math.huge

        elseif state.sort == "absolute" then
            x = ad and math.abs(ad)
                or -math.huge

            y = bd and math.abs(bd)
                or -math.huge

        elseif state.sort == "highest" then
            x = av or -math.huge
            y = bv or -math.huge

        elseif state.sort == "lowest" then
            x = av and -av or -math.huge
            y = bv and -bv or -math.huge
        end

        if x ~= nil and x ~= y then
            return x > y
        end

        if a.name ~= b.name then
            return a.name < b.name
        end

        return a.key < b.key
    end)

    return entries
end

local function get_breadcrumb(state)
    local names = {}

    for _, item in ipairs(state.stack) do
        table.insert(names, item.node.name)
    end

    table.insert(names, state.node.name)

    return table.concat(names, " / ")
end

local function render(state)
    local window = state.window
    local buf = window.buf
    local win = window.win

    if not vim.api.nvim_win_is_valid(win)
        or not vim.api.nvim_buf_is_valid(buf) then

        return
    end

    local width = vim.api.nvim_win_get_width(win)

    local name_width = math.max(
        12,
        width - 49
    )

    local lines = {}
    local highlights = {}
    local row_map = {}

    local function add(text, color)
        table.insert(lines, text)

        if color and #text > 0 then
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
        if end_col <= start_col then
            return
        end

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

    local function add_metric(
        name, old, new, metric
    )
        local delta

        if old ~= nil and new ~= nil then
            delta = new - old
        end

        local prefix = "  "
            .. fit(name, name_width)

        local old_text = string.format(
            "%14s",
            format_value(old, metric)
        )

        local new_text = string.format(
            " %14s",
            format_value(new, metric)
        )

        local delta_text = string.format(
            " %14s",
            format_delta(delta, metric)
        )

        local text = prefix
            .. old_text
            .. new_text
            .. delta_text

        local row = add(text)

        hl(
            row,
            #prefix + #old_text + #new_text,
            #text,
            delta_color(delta, metric)
        )
    end

    local function progress_bar(label, stats, color)
        local value = get_value(
            stats,
            "percent"
        )

        if value == nil then
            add(
                "  " .. label .. ": N/A",
                "muted"
            )

            return
        end

        local bar_width = math.max(
            10,
            math.min(50, width - 30)
        )

        local filled = math.floor(
            bar_width
                * math.max(
                    0,
                    math.min(100, value)
                )
                / 100
        )

        local prefix = "  "
            .. fit(label, 12)

        local bar = string.rep("━", filled)

        local empty = string.rep(
            "─",
            bar_width - filled
        )

        local suffix = string.format(
            " %.2f%%",
            value
        )

        local text = prefix
            .. bar
            .. empty
            .. suffix

        local row = add(text)

        hl(
            row,
            #prefix,
            #prefix + #bar,
            color
        )

        hl(
            row,
            #prefix + #bar,
            #prefix + #bar + #empty,
            "muted"
        )
    end

    local node = state.node
    local old = node.stats.old
    local new = node.stats.new

    add("")
    add("  COVERAGE COMPARISON", "title")

    add(
        "  " .. get_breadcrumb(state),
        "text"
    )

    add(
        "  Baseline: "
            .. snapshot_name(
                state.comparison.baseline
            ),
        "muted"
    )

    add(
        "  Candidate: "
            .. snapshot_name(
                state.comparison.candidate
            ),
        "muted"
    )

    add(
        "  Scope: "
            .. state.comparison.scope,
        "muted"
    )

    add("")

    progress_bar("Baseline", old, "title")
    progress_bar("Candidate", new, "green")

    add("")
    separator()

    add(
        "  "
            .. fit("METRIC", name_width)
            .. string.format(
                "%14s %14s %14s",
                "BASELINE",
                "CANDIDATE",
                "DELTA"
            ),
        "title"
    )

    separator()

    for _, metric in ipairs(metrics) do
        add_metric(
            metric.name,
            get_value(old, metric.value),
            get_value(new, metric.value),
            metric.value
        )
    end

    add("")

    if node.children_unavailable then
        add(
            "  Function comparison unavailable",
            "yellow"
        )
    end

    if node.ambiguous then
        add(
            "  Ambiguous function match",
            "yellow"
        )
    end

    if node.kind == "project" then
        local counts = state.comparison.counts

        for _, kind in ipairs({
            "package",
            "file",
            "function",
            "method",
        }) do
            local c = counts[kind]

            add(string.format(
                "  %-10s Improved: %d"
                    .. "  Regressed: %d"
                    .. "  Added: %d"
                    .. "  Removed: %d"
                    .. "  Changed: %d"
                    .. "  Unchanged: %d"
                    .. "  N/A: %d",

                kind,
                c.improved,
                c.regressed,
                c.added,
                c.removed,
                c.changed,
                c.unchanged,
                c.unavailable
            ), "muted")
        end

        add("")
    end

    separator()

    add(
        "  Sort: "
            .. mode_name(sort_modes, state.sort)
            .. "    Filter: "
            .. mode_name(filter_modes, state.filter)
            .. "    Metric: "
            .. mode_name(metrics, state.metric),
        "muted"
    )

    add("")

    local heading = "NAME"

    if node.kind == "project" then
        heading = "PACKAGE"
    elseif node.kind == "package" then
        heading = "FILE"
    elseif node.kind == "file" then
        heading = "FUNCTION / METHOD"
    end

    add(
        "  "
            .. fit(heading, name_width)
            .. string.format(
                "%14s %14s %14s",
                "BASELINE",
                "CANDIDATE",
                "DELTA"
            ),
        "title"
    )

    separator()

    local entries = get_entries(state)

    local first_row = #lines + 1

    for _, item in ipairs(entries) do
        local marker = "  "

        if #item.children > 0 then
            marker = "› "
        end

        if item.ambiguous then
            marker = "? "
        end

        local prefix = "  "
            .. fit(
                marker .. item.name,
                name_width
            )

        local old_value = get_value(
            item.stats.old,
            state.metric
        )

        local new_value = get_value(
            item.stats.new,
            state.metric
        )

        local delta = get_delta(
            item,
            state.metric
        )

        local old_text = string.format(
            "%14s",
            format_value(
                old_value,
                state.metric
            )
        )

        local new_text = string.format(
            " %14s",
            format_value(
                new_value,
                state.metric
            )
        )

        local delta_text = format_delta(
            delta,
            state.metric
        )

        local color = delta_color(
            delta,
            state.metric
        )

        if item.status == "added" then
            delta_text = "NEW"
            color = "green"

        elseif item.status == "removed" then
            delta_text = "DEL"
            color = "red"
        end

        if item.ambiguous then
            color = "yellow"
        end

        delta_text = string.format(
            " %14s",
            delta_text
        )

        local text = prefix
            .. old_text
            .. new_text
            .. delta_text

        local row = add(text)

        row_map[row] = item

        hl(
            row,
            #prefix + #old_text + #new_text,
            #text,
            color
        )
    end

    if #entries == 0 then
        add(
            "  No matching entries",
            "muted"
        )
    end

    add("")
    separator()

    add(
        "  Enter: Open   BS: Back   o: Source"
            .. "   s: Sort",
        "muted"
    )

    add(
        "  f: Filter     x: Swap   m: Metric"
            .. "   q: Close",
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

                hl_group =
                    "GoCoverageComparison_"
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

local function open_source(state, item)
    if not item then
        return
    end

    if not item.new then
        notify(
            "Source is absent from candidate",
            vim.log.levels.WARN
        )
        return
    end

    local source = item.new

    local file
    local profile_path

    if item.kind == "file" then
        file = source.path
        profile_path = source.profile_path

    elseif item.kind == "function"
        or item.kind == "method" then

        file = source.file

        local parent = state.node.new

        if parent
            and parent.kind == "file" then

            profile_path = parent.profile_path
        end

    else
        return
    end

    if not file
        or vim.fn.filereadable(file) ~= 1 then

        notify(
            "Source unavailable",
            vim.log.levels.WARN
        )
        return
    end

    if item.kind == "function"
        or item.kind == "method" then

        local entry = state.comparison.candidate

        local result = {
            root = entry.root,
            module = entry.module,
            hashes = entry.hashes,
        }

        if item.ambiguous
            or source.stale
            or source.error
            or not profile_path
            or not history.is_fresh(
                result,
                profile_path
            ) then

            notify(
                "Coverage positions are outdated"
                    .. " or ambiguous",
                vim.log.levels.WARN
            )

            return
        end
    end

    close(state)

    vim.cmd(
        "edit " .. vim.fn.fnameescape(file)
    )

    if source.row then
        local buf = vim.api.nvim_get_current_buf()

        local row = math.max(
            1,
            math.min(
                source.row,
                vim.api.nvim_buf_line_count(buf)
            )
        )

        local line = vim.api.nvim_buf_get_lines(
            buf,
            row - 1,
            row,
            false
        )[1] or ""

        local col = math.max(
            0,
            math.min(
                source.col or 0,
                #line
            )
        )

        vim.api.nvim_win_set_cursor(
            0,
            { row, col }
        )

        vim.cmd("normal! zvzz")
    end
end

local function enter(state)
    local item = get_selected(state)

    if not item then
        return
    end

    if item.kind == "function"
        or item.kind == "method" then

        open_source(state, item)
        return
    end

    table.insert(state.stack, {
        node = state.node,

        cursor = vim.api.nvim_win_get_cursor(
            state.window.win
        )[1],
    })

    state.node = item
    state.cursor = nil

    render(state)
end

local function back(state)
    local previous = table.remove(
        state.stack
    )

    if not previous then
        return
    end

    state.node = previous.node
    state.cursor = previous.cursor

    render(state)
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

local function select_mode(state, field, modes)
    vim.ui.select(modes, {
        prompt = "Select " .. field,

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

        if state.metric == "statements" then
            if state.filter == "improved"
                or state.filter == "regressed" then

                state.filter = "all"
            end
        end

        render(state)
    end)
end

local function swap(state)
    local result, err = comparison.swap(
        state.comparison
    )

    if not result then
        notify(
            err,
            vim.log.levels.ERROR
        )

        return
    end

    state.comparison = result
    state.node = result.tree
    state.stack = {}
    state.cursor = nil

    render(state)
end

function M.open(result)
    if not result then
        return
    end

    define_highlights()

    local state = {
        comparison = result,
        node = result.tree,

        stack = {},
        row_map = {},

        sort = "name",
        filter = "all",
        metric = "percent",

        source_win =
            vim.api.nvim_get_current_win(),
    }

    local window = require("snacks").win({
        title = " Coverage Comparison ",
        title_pos = "center",

        position = "float",

        width = 0.95,
        height = 0.90,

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
            filetype = "go-coverage-comparison",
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
        enter(state)
    end, "Open comparison entry")

    map("<BS>", function()
        back(state)
    end, "Previous comparison level")

    map("o", function()
        local item = get_selected(state)

        if not item
            and state.node.kind == "file" then

            item = state.node
        end

        open_source(state, item)
    end, "Open candidate source")

    map("s", function()
        select_mode(
            state,
            "sort",
            sort_modes
        )
    end, "Sort comparison")

    map("f", function()
        select_mode(
            state,
            "filter",
            filter_modes
        )
    end, "Filter comparison")

    map("m", function()
        select_mode(
            state,
            "metric",
            metrics
        )
    end, "Select comparison metric")

    map("x", function()
        swap(state)
    end, "Swap baseline and candidate")

    map("j", function()
        move(state, 1)
    end, "Next comparison entry")

    map("k", function()
        move(state, -1)
    end, "Previous comparison entry")

    map("<Down>", function()
        move(state, 1)
    end, "Next comparison entry")

    map("<Up>", function()
        move(state, -1)
    end, "Previous comparison entry")
end

return M

