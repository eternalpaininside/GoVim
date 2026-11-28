local M = {}

local config = require("go_tools.statistics.config")
local scanner = require("go_tools.statistics.scanner")
local aggregator = require("go_tools.statistics.aggregator")
local history = require("go_tools.statistics.history")

local projects = {}
local running = {}
local restored = {}

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, {
        title = "Project Statistics",
    })
end

local function get_root()
    local root = scanner.get_root()

    if not root then
        notify(
            "Project root not found",
            vim.log.levels.WARN
        )
    end

    return root
end

local function run(args, root, callback)
    local ok, err = pcall(function()
        vim.system(args, {
            cwd = root,
            text = true,
        }, function(result)
            vim.schedule(function()
                callback(result)
            end)
        end)
    end)

    if not ok then
        callback({
            code = -1,
            stdout = "",
            stderr = tostring(err),
        })
    end
end

local function collect_dependencies(root, callback)
    if vim.fn.executable("go") ~= 1 then
        callback(nil)
        return
    end

    run({
        "go", "mod", "edit", "-json",
    }, root, function(process)
        if process.code ~= 0 then
            callback(nil)
            return
        end

        local ok, data = pcall(
            vim.json.decode,
            process.stdout
        )

        if not ok then
            callback(nil)
            return
        end

        local result = {
            direct = 0,
            indirect = 0,
            total = 0,
        }

        local requirements = data.Require

        if type(requirements) ~= "table" then
            requirements = {}
        end

        for _, dependency in ipairs(requirements) do
            result.total = result.total + 1

            if dependency.Indirect then
                result.indirect = result.indirect + 1
            else
                result.direct = result.direct + 1
            end
        end

        callback(result)
    end)
end

local function collect_git(root, callback)
    if vim.fn.executable("git") ~= 1 then
        callback(nil)
        return
    end

    run({
        "git", "rev-parse", "--is-inside-work-tree",
    }, root, function(process)
        if process.code ~= 0 then
            callback(nil)
            return
        end

        local result = {}

        local commands = {
            {
                key = "branch",
                args = {
                    "git", "rev-parse",
                    "--abbrev-ref", "HEAD",
                },
                parse = vim.trim,
            },
            {
                key = "commit",
                args = {
                    "git", "rev-parse", "--short", "HEAD",
                },
                parse = vim.trim,
            },
            {
                key = "commits",
                args = {
                    "git", "rev-list", "--count", "HEAD",
                },
                parse = function(value)
                    return tonumber(vim.trim(value))
                end,
            },
            {
                key = "authors",
                args = {
                    "git", "log", "--format=%ae", "HEAD",
                },
                parse = function(value)
                    local authors = {}

                    for _, email in ipairs(vim.split(
                        value, "\n", {
                            plain = true,
                            trimempty = true,
                        }
                    )) do
                        authors[email:lower()] = true
                    end

                    return vim.tbl_count(authors)
                end,
            },
            {
                key = "dirty",
                args = {
                    "git", "status", "--porcelain",
                },
                parse = function(value)
                    return vim.trim(value) ~= ""
                end,
            },
        }

        local pending = #commands

        for _, command in ipairs(commands) do
            run(command.args, root, function(response)
                if response.code == 0 then
                    result[command.key] = command.parse(
                        response.stdout or ""
                    )
                end

                pending = pending - 1

                if pending == 0 then
                    callback(result)
                end
            end)
        end
    end)
end

local function enrich(result, options, callback)
    local pending = 0

    if options.include_dependencies then
        pending = pending + 1
    end

    if options.include_git then
        pending = pending + 1
    end

    if pending == 0 then
        callback(result)
        return
    end

    local function done()
        pending = pending - 1

        if pending == 0 then
            callback(result)
        end
    end

    if options.include_dependencies then
        collect_dependencies(result.root, function(data)
            result.dependencies = data
            done()
        end)
    end

    if options.include_git then
        collect_git(result.root, function(data)
            result.git = data
            done()
        end)
    end
end

local function analyze(root, callback)
    if running[root] then
        table.insert(running[root], callback)
        return
    end

    local options = config.get()

    if options.autosave then
        local ok, err = pcall(vim.cmd, "wall")

        if not ok then
            notify(tostring(err), vim.log.levels.ERROR)
            callback(nil)
            return
        end
    end

    running[root] = { callback }

    local function finish(result, err)
        local callbacks = running[root] or {}

        running[root] = nil

        if err then
            notify(err, vim.log.levels.ERROR)
        end

        for _, handler in ipairs(callbacks) do
            local ok, failure = pcall(handler, result)

            if not ok then
                notify(
                    tostring(failure),
                    vim.log.levels.ERROR
                )
            end
        end
    end

    notify("Analyzing project...")

    scanner.scan(root, options, function(files, err, report)
        if not files then
            finish(nil, err)
            return
        end

        local ok, result = pcall(
            aggregator.build,
            root,
            files,
            report
        )

        if not ok then
            finish(nil, tostring(result))
            return
        end

        enrich(result, options, function(data)
            data.options = vim.deepcopy(options)

            projects[root] = data

            if options.auto_save_snapshot then
                local saved, save_error =
                    history.save(data)

                if not saved then
                    notify(save_error, vim.log.levels.WARN)
                end
            end

            notify(string.format(
                "Analysis complete: %d files, %d cached",
                data.totals.files,
                report.cached
            ))

            finish(data)
        end)
    end)
end

local function get_result(root, callback)
    if projects[root] then
        callback(projects[root])
        return
    end

    if config.get().auto_restore_snapshot
        and not restored[root] then

        restored[root] = true

        local snapshot = history.latest(root)

        if snapshot then
            projects[root] = snapshot

            notify(
                "Restored snapshot. Press r to refresh."
            )

            callback(snapshot)
            return
        end
    end

    analyze(root, callback)
end

local function snapshot_label(entry)
    return string.format(
        "%s | %s | %d LOC",
        os.date("%Y-%m-%d %H:%M:%S", entry.timestamp),
        entry.name or "Snapshot",
        entry.totals.code
    )
end

local function compare(root)
    local snapshots = history.list(root)

    if #snapshots < 2 then
        notify(
            "At least two snapshots are required",
            vim.log.levels.WARN
        )
        return
    end

    vim.ui.select(snapshots, {
        prompt = "Select baseline snapshot",
        format_item = snapshot_label,
    }, function(before)
        if not before then
            return
        end

        local candidates = {}

        for _, entry in ipairs(snapshots) do
            if entry.id ~= before.id then
                table.insert(candidates, entry)
            end
        end

        vim.ui.select(candidates, {
            prompt = "Select comparison snapshot",
            format_item = snapshot_label,
        }, function(after)
            if not after then
                return
            end

            local old, old_error = history.load(before)
            local new, new_error = history.load(after)

            if not old or not new then
                notify(
                    old_error or new_error,
                    vim.log.levels.ERROR
                )
                return
            end

            require(
                "go_tools.statistics.comparison_view"
            ).open(old, new)
        end)
    end)
end

local function save(result, callback)
    vim.ui.input({
        prompt = "Snapshot name: ",
    }, function(name)
        if name == nil then
            return
        end

        local ok, err = history.save(
            result,
            name ~= "" and name or nil
        )

        if not ok then
            notify(err, vim.log.levels.ERROR)
            return
        end

        notify("Statistics snapshot saved")

        if callback then
            callback()
        end
    end)
end

local function export(result)
    vim.ui.select({
        "JSON",
        "CSV",
        "Markdown",
    }, {
        prompt = "Export format",
    }, function(format)
        if not format then
            return
        end

        local extensions = {
            JSON = "json",
            CSV = "csv",
            Markdown = "md",
        }

        local default_path = vim.fs.joinpath(
            result.root,
            "project-statistics." .. extensions[format]
        )

        vim.ui.input({
            prompt = "Export path: ",
            default = default_path,
            completion = "file",
        }, function(path)
            if not path or path == "" then
                return
            end

            path = vim.fn.fnamemodify(path, ":p")

            local function write()
                local ok, err = history.export(
                    result, format, path
                )

                if not ok then
                    notify(err, vim.log.levels.ERROR)
                    return
                end

                notify("Exported: " .. path)
            end

            if vim.uv.fs_lstat(path) then
                vim.ui.select({
                    "Cancel",
                    "Overwrite",
                }, {
                    prompt = "Export file already exists",
                }, function(choice)
                    if choice == "Overwrite" then
                        write()
                    end
                end)
            else
                write()
            end
        end)
    end)
end

local function open_view(result, tab)
    require("go_tools.statistics.view").open(
        result,
        {
            refresh = analyze,
            save = save,
            compare = compare,
            export = export,
            configure = M.configure,
        },
        tab
    )
end

function M.open()
    local root = get_root()

    if root then
        get_result(root, function(result)
            if result then
                open_view(result)
            end
        end)
    end
end

function M.refresh()
    local root = get_root()

    if root then
        analyze(root, function(result)
            if result then
                open_view(result)
            end
        end)
    end
end

function M.open_history()
    local root = get_root()

    if root then
        get_result(root, function(result)
            if result then
                open_view(result, "History")
            end
        end)
    end
end

function M.compare()
    local root = get_root()

    if root then
        compare(root)
    end
end

function M.save_snapshot()
    local root = get_root()

    if root then
        get_result(root, function(result)
            if result then
                save(result)
            end
        end)
    end
end

function M.export()
    local root = get_root()

    if root then
        get_result(root, function(result)
            if result then
                export(result)
            end
        end)
    end
end

function M.configure()
    require("go_tools.statistics.config_view").open()
end

function M.clear_cache()
    scanner.clear()
end

return M
