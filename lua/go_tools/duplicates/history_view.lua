local M = {}

local ui = require("go_tools.duplicates.ui")
local history = require("go_tools.duplicates.history")
local config = require("go_tools.duplicates.config")
local export = require("go_tools.duplicates.export")

M.sorts = {
    "date",
    "name",
    "density",
    "groups",
    "lines",
    "tokens",
}

M.sort_labels = {
    date = "Date",
    name = "Name",
    density = "Duplication density",
    groups = "Duplicate groups",
    lines = "Duplicated lines",
    tokens = "Duplicated tokens",
}

local sort_fields = {
    date = "timestamp",
    name = "name",
    density = "density",
    groups = "group_count",
    lines = "duplicated_lines",
    tokens = "duplicated_tokens",
}

function M.new_state()
    return {
        entries = {},
        snapshots = {},
        expanded = {},

        search = "",
        sort = "date",
        descending = true,

        root = nil,
    }
end

function M.snapshot_id(entry)
    return "history:" .. entry.id
end

function M.reload(state, root)
    state.root = root
    state.entries = history.list(root)
    state.snapshots = {}

    local existing = {}

    for _, entry in ipairs(state.entries) do
        existing[entry.id] = true
    end

    for id in pairs(state.expanded) do
        if not existing[id] then
            state.expanded[id] = nil
        end
    end
end

function M.load(state, entry)
    if state.snapshots[entry.id] then
        return state.snapshots[entry.id]
    end

    local snapshot, err = history.load(
        state.root,
        entry.id
    )

    if not snapshot then
        return nil, err
    end

    state.snapshots[entry.id] = snapshot

    return snapshot
end

function M.select(entries, state)
    local result = {}
    local search = state.search:lower()

    for _, entry in ipairs(entries) do
        local git = entry.git or {}

        local text = table.concat({
            entry.name or "",
            entry.id or "",
            git.branch or "",
            git.commit or "",
            os.date(
                "%d.%m.%Y %H:%M:%S",
                entry.timestamp
            ),
        }, " "):lower()

        if search == ""
            or text:find(search, 1, true) then

            table.insert(result, entry)
        end
    end

    local field = sort_fields[state.sort]
        or "timestamp"

    table.sort(result, function(a, b)
        local av = a[field]
        local bv = b[field]

        if field == "name" then
            av = (av or ""):lower()
            bv = (bv or ""):lower()
        else
            av = av or 0
            bv = bv or 0
        end

        if av == bv then
            return a.id > b.id
        end

        if state.descending then
            return av > bv
        end

        return av < bv
    end)

    return result
end

function M.toggle(state, entry)
    state.expanded[entry.id] =
        not state.expanded[entry.id]
end

function M.expand_all(state, entries)
    for _, entry in ipairs(entries) do
        state.expanded[entry.id] = true
    end
end

function M.collapse_all(state)
    state.expanded = {}
end

local function signed_density(value)
    return string.format("%+.2f pp", value)
end

local function overview(document, entries)
    ui.heading(document, "History overview")

    local latest = entries[1]
    local oldest = entries[#entries]

    if not latest then
        ui.empty(document, "No saved snapshots")
        return
    end

    local change = latest.density
        - oldest.density

    ui.big_cards(document, {
        {
            "Snapshots",
            #entries,
            "blue",
        },
        {
            "Latest density (%)",
            latest.density,
            ui.density_color(latest.density),
        },
        {
            "Density change (pp)",
            change,
            ui.density_change_color(change),
        },
    })

    ui.metric(
        document,
        "Latest snapshot",
        latest.name
    )

    ui.metric(
        document,
        "First snapshot",
        oldest.name
    )

    if #entries > 1 then
        local previous = entries[2]

        local delta = latest.density
            - previous.density

        ui.metric(
            document,
            "Change since previous",
            signed_density(delta),
            ui.density_change_color(delta)
        )
    end
end

local function trend(document, entries)
    ui.heading(document, "Duplication trend")

    if #entries < 2 then
        ui.empty(
            document,
            "At least two snapshots are required"
        )

        return
    end

    local points = {}

    -- Отображаем последние 12 снимков
    -- в хронологическом порядке.
    for index = math.min(#entries, 12), 1, -1 do
        local entry = entries[index]

        table.insert(points, {
            value = entry.density,
            label = os.date(
                "%d.%m",
                entry.timestamp
            ),
        })
    end

    ui.chart(document, points, 8)

    ui.add(document, "")

    ui.metric(
        document,
        "Line duplication density",
        "Last " .. #points .. " snapshots",
        "muted"
    )
end

local function snapshot_details(document, state, entry)
    local snapshot, err = M.load(state, entry)

    if not snapshot then
        ui.empty(
            document,
            tostring(err or "Cannot load snapshot")
        )

        return
    end

    local data = snapshot.data
    local git = snapshot.git or {}

    ui.add(document, "")

    ui.metric(
        document,
        "    Saved at",
        os.date(
            "%d.%m.%Y %H:%M:%S",
            snapshot.timestamp
        )
    )

    ui.metric(
        document,
        "    Branch",
        git.branch or "N/A",
        "purple"
    )

    ui.metric(
        document,
        "    Commit",
        git.commit
            and git.commit:sub(1, 12)
            or "N/A",
        "cyan"
    )

    ui.add(document, "")

    local metrics = {
        { "Analyzed files", data.total_files },
        { "Affected files", data.affected_files },
        { "Skipped files", data.skipped_files },

        { "Total lines", data.total_lines },
        { "Duplicated lines", data.duplicated_lines },

        { "Total tokens", data.total_tokens },
        { "Duplicated tokens", data.duplicated_tokens },

        { "Duplicate groups", data.group_count },
        { "Occurrences", data.occurrence_count },
        { "Pairs", data.pair_count },
    }

    for _, metric in ipairs(metrics) do
        ui.metric(
            document,
            "    " .. metric[1],
            ui.number(metric[2])
        )
    end

    ui.metric(
        document,
        "    Average similarity",
        ui.similarity(data.average_similarity),
        ui.similarity_color(data.average_similarity)
    )

    ui.add(document, "")

    ui.density_bar(
        document,
        "    Line density",
        data.density
    )

    ui.density_bar(
        document,
        "    Token density",
        data.token_density
    )

    ui.distribution(document, data.kinds)

    ui.add(document, "")
    ui.separator(document)
end

local function snapshots(document, state)
    ui.heading(document, "Saved snapshots")

    local entries = M.select(
        state.entries,
        state
    )

    ui.metric(
        document,
        "Showing",
        string.format(
            "%d / %d",
            #entries,
            #state.entries
        )
    )

    ui.metric(
        document,
        "Sort",
        (M.sort_labels[state.sort] or state.sort)
            .. (state.descending and " ↓" or " ↑")
    )

    if state.search ~= "" then
        ui.metric(
            document,
            "Search",
            state.search,
            "cyan"
        )
    end

    ui.add(document, "")

    if #entries == 0 then
        ui.empty(
            document,
            "No matching snapshots"
        )

        return
    end

    local columns = ui.columns(document, {
        {
            name = "Snapshot",
            color = "text",
        },
        {
            name = "Date",
            width = 16,
        },
        {
            name = "Groups",
            width = 8,
            right = true,
        },
        {
            name = "Lines",
            width = 10,
            right = true,
        },
        {
            name = "Density",
            width = 10,
            right = true,
        },
    })

    if not columns then
        ui.empty(document, "Window is too narrow")
        return
    end

    ui.table_header(document, columns)

    for _, entry in ipairs(entries) do
        local expanded = state.expanded[entry.id]

        columns[5].color =
            ui.density_color(entry.density)

        ui.table_row(document, columns, {
            (expanded and "▾ " or "▸ ")
                .. entry.name,

            os.date(
                "%d.%m.%y %H:%M",
                entry.timestamp
            ),

            ui.number(entry.group_count),
            ui.number(entry.duplicated_lines),
            ui.percent(entry.density),
        }, {
            kind = "snapshot",
            entry = entry,
        }, M.snapshot_id(entry))

        if expanded then
            snapshot_details(
                document,
                state,
                entry
            )
        end
    end
end

function M.render(document, result, state)
    state = state or M.new_state()

    if state.root ~= result.root then
        M.reload(state, result.root)
    end

    overview(document, state.entries)
    trend(document, state.entries)
    snapshots(document, state)
end

local function notify_error(err)
    vim.notify(
        tostring(err),
        vim.log.levels.ERROR
    )
end

function M.save(state, result, complete)
    vim.ui.input({
        prompt = "Snapshot name: ",
        default = os.date("%Y-%m-%d %H:%M:%S"),
    }, function(name)
        if name == nil then
            return
        end

        name = vim.trim(name)

        if name == "" then
            notify_error("Snapshot name is empty")
            return
        end

        local snapshot, err = history.save(
            result.root,
            result,
            {
                name = name,
                settings = result.settings
                    or config.get(),
                git = result.git,
            }
        )

        if not snapshot then
            notify_error(err)
            return
        end

        M.reload(state, result.root)

        vim.notify(
            "Snapshot saved: " .. snapshot.name,
            vim.log.levels.INFO
        )

        complete(M.snapshot_id(snapshot))
    end)
end

function M.rename(state, entry, complete)
    vim.ui.input({
        prompt = "Rename snapshot: ",
        default = entry.name,
    }, function(name)
        if name == nil then
            return
        end

        local ok, err = history.rename(
            state.root,
            entry.id,
            name
        )

        if not ok then
            notify_error(err)
            return
        end

        M.reload(state, state.root)

        complete(M.snapshot_id(entry))
    end)
end

function M.delete(state, entry, complete)
    vim.ui.select({
        "Cancel",
        "Delete",
    }, {
        prompt = "Delete " .. entry.name .. "?",
    }, function(choice)
        if choice ~= "Delete" then
            return
        end

        local ok, err = history.delete(
            state.root,
            entry.id
        )

        if not ok then
            notify_error(err)
            return
        end

        M.reload(state, state.root)

        vim.notify(
            "Snapshot deleted",
            vim.log.levels.INFO
        )

        complete()
    end)
end

local function snapshot_result(snapshot)
    return {
        root = snapshot.root,
        timestamp = snapshot.timestamp,
        git = snapshot.git,

        statistics = snapshot.data,
        groups = snapshot.data.groups or {},
    }
end

function M.export(state, entry)
    local snapshot, err = M.load(state, entry)

    if not snapshot then
        notify_error(err)
        return
    end

    local result = snapshot_result(snapshot)

    local function write(format, category)
        local extension = format == "markdown"
            and "md"
            or format

        local filename = "duplicates-"
            .. snapshot.id
            .. (category and "-" .. category or "")
            .. "." .. extension

        vim.ui.input({
            prompt = "Export path: ",
            default = vim.fs.joinpath(
                state.root,
                filename
            ),
            completion = "file",
        }, function(path)
            if not path or vim.trim(path) == "" then
                return
            end

            path = vim.fn.fnamemodify(
                vim.fn.expand(path),
                ":p"
            )

            local function perform(overwrite)
                local ok, write_error = export.write(
                    result,
                    path,
                    format,
                    {
                        category = category,
                        overwrite = overwrite,
                    }
                )

                if not ok then
                    notify_error(write_error)
                    return
                end

                vim.notify(
                    "Exported: " .. path,
                    vim.log.levels.INFO
                )
            end

            if vim.fn.filereadable(path) == 1 then
                vim.ui.select({
                    "Cancel",
                    "Overwrite",
                }, {
                    prompt = "File already exists",
                }, function(choice)
                    if choice == "Overwrite" then
                        perform(true)
                    end
                end)
            else
                perform(false)
            end
        end)
    end

    vim.ui.select({
        "json",
        "csv",
        "markdown",
    }, {
        prompt = "Export format",
    }, function(format)
        if not format then
            return
        end

        if format == "csv" then
            vim.ui.select({
                "files",
                "packages",
                "groups",
                "occurrences",
            }, {
                prompt = "CSV category",
            }, function(category)
                if category then
                    write(format, category)
                end
            end)
        else
            write(format)
        end
    end)
end

local comparison_metrics = {
    { "Analyzed files", "total_files" },
    { "Affected files", "affected_files" },
    { "Skipped files", "skipped_files" },

    { "Total lines", "total_lines" },
    { "Duplicated lines", "duplicated_lines" },

    { "Total tokens", "total_tokens" },
    { "Duplicated tokens", "duplicated_tokens" },

    { "Duplicate groups", "group_count" },
    { "Occurrences", "occurrence_count" },
    { "Pairs", "pair_count" },

    { "Line density", "density", true },
    { "Token density", "token_density", true },
}

local function comparison_document(left, right, width)
    local document = ui.new(width)

    ui.heading(document, "Snapshot comparison")

    ui.metric(
        document,
        "Baseline",
        left.name,
        "blue"
    )

    ui.metric(
        document,
        "Target",
        right.name,
        "cyan"
    )

    if not vim.deep_equal(
        left.settings,
        right.settings
    ) then
        ui.add(document, "")
        ui.add(
            document,
            "  Warning: analysis settings differ",
            "yellow"
        )
    end

    local change = right.data.density
        - left.data.density

    ui.heading(document, "Density change")

    ui.big_cards(document, {
        {
            "Baseline (%)",
            left.data.density,
            ui.density_color(left.data.density),
        },
        {
            "Target (%)",
            right.data.density,
            ui.density_color(right.data.density),
        },
        {
            "Change (pp)",
            change,
            ui.density_change_color(change),
        },
    })

    ui.heading(document, "Metrics")

    local columns = ui.columns(document, {
        { name = "Metric" },
        {
            name = "Baseline",
            width = 13,
            right = true,
        },
        {
            name = "Target",
            width = 13,
            right = true,
        },
        {
            name = "Change",
            width = 14,
            right = true,
        },
    })

    if not columns then
        ui.empty(document, "Window is too narrow")
        return document
    end

    ui.table_header(document, columns)

    for _, metric in ipairs(comparison_metrics) do
        local a = left.data[metric[2]] or 0
        local b = right.data[metric[2]] or 0
        local delta = b - a

        local format = metric[3]
            and ui.percent
            or ui.number

        local duplicated = metric[2]:find(
            "^duplicated_"
        )

        local meaningful = duplicated
            or metric[3]
            or metric[2] == "group_count"
            or metric[2] == "occurrence_count"
            or metric[2] == "pair_count"
            or metric[2] == "affected_files"

        columns[4].color = meaningful
            and ui.density_change_color(delta)
            or "text"

        ui.table_row(document, columns, {
            metric[1],
            format(a),
            format(b),
            metric[3]
                and signed_density(delta)
                or ui.delta(delta),
        })
    end

    ui.heading(document, "Duplicate types")

    ui.table_header(document, columns)

    for _, kind in ipairs({
        "exact",
        "structural",
        "similar",
    }) do
        local a = left.data.kinds[kind] or 0
        local b = right.data.kinds[kind] or 0

        columns[4].color =
            ui.density_change_color(b - a)

        ui.table_row(document, columns, {
            ui.kind_label(kind),
            ui.number(a),
            ui.number(b),
            ui.delta(b - a),
        })
    end

    return document
end

function M.open_comparison(left, right)
    local window = ui.window(
        " Snapshot Comparison ",
        "go_duplicates_comparison"
    )

    local function render()
        if not vim.api.nvim_win_is_valid(
            window.win
        ) then
            return
        end

        local width = math.max(
            1,
            vim.api.nvim_win_get_width(window.win) - 2
        )

        local document = comparison_document(
            left,
            right,
            width
        )

        ui.render(window, document)

        ui.footer(
            window,
            "s Swap · q Close"
        )
    end

    vim.keymap.set("n", "s", function()
        left, right = right, left
        render()
    end, {
        buffer = window.buf,
        silent = true,
    })

    vim.keymap.set("n", "q", function()
        window:close()
    end, {
        buffer = window.buf,
        silent = true,
    })

    local group = vim.api.nvim_create_augroup(
        "DuplicateHistoryComparison_" .. window.buf,
        { clear = true }
    )

    vim.api.nvim_create_autocmd("VimResized", {
        group = group,
        callback = function()
            vim.schedule(render)
        end,
    })

    vim.api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buffer = window.buf,
        once = true,
        callback = function()
            pcall(
                vim.api.nvim_del_augroup_by_id,
                group
            )
        end,
    })

    render()
end

function M.compare(state, entry)
    local candidates = {}

    for _, other in ipairs(state.entries) do
        if other.id ~= entry.id then
            table.insert(candidates, other)
        end
    end

    if #candidates == 0 then
        vim.notify(
            "At least two snapshots are required",
            vim.log.levels.WARN
        )

        return
    end

    vim.ui.select(candidates, {
        prompt = "Select target snapshot",

        format_item = function(item)
            return string.format(
                "%s | %s | %s",
                item.name,
                os.date(
                    "%d.%m.%Y %H:%M",
                    item.timestamp
                ),
                ui.percent(item.density)
            )
        end,
    }, function(choice)
        if not choice then
            return
        end

        local left, left_error = M.load(
            state,
            entry
        )

        local right, right_error = M.load(
            state,
            choice
        )

        if not left or not right then
            notify_error(
                left_error or right_error
            )

            return
        end

        M.open_comparison(left, right)
    end)
end

return M
