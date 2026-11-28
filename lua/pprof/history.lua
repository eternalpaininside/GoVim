local M = {}

local storage = vim.fn.stdpath("data") .. "/pprof/projects"

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, {
        title = "Pprof History",
    })
end

local function get_project_root(path)
    path = path or vim.api.nvim_buf_get_name(0)

    if path == "" then
        path = vim.fn.getcwd()
    end

    return vim.fs.root(path, {
        "go.work",
        "go.mod",
        ".git",
    }) or (
        vim.fn.isdirectory(path) == 1
        and path
        or vim.fs.dirname(path)
    )
end

local function get_project_directory(path)
    local root = get_project_root(path)

    root = vim.uv.fs_realpath(root) or root

    local name = vim.fn.fnamemodify(root, ":t")
    local hash = vim.fn.sha256(root):sub(1, 8)

    return storage .. "/" .. name .. "-" .. hash
end

-- Storage

function M.create_directory(path)
    local project = get_project_directory(path)

    vim.fn.mkdir(project, "p")

    local name = vim.fn.fnamemodify(
        vim.fn.tempname(), ":t"
    )

    local directory = project
        .. "/"
        .. os.date("%Y%m%d_%H%M%S")
        .. "_"
        .. name

    vim.fn.mkdir(directory, "p")

    return directory
end

function M.save(context)
    local metadata = {
        benchmark = context.benchmark,
        cwd = context.cwd,
        directory = context.directory,
        profile = context.profile,
        binary = context.binary,
        kind = context.kind,
        created_at = os.time(),
    }

    local path = context.directory .. "/metadata.json"

    local result = vim.fn.writefile({
        vim.json.encode(metadata),
    }, path)

    if result ~= 0 then
        notify(
            "Cannot save profile metadata",
            vim.log.levels.ERROR
        )

        return false
    end

    return true
end

local function read_metadata(directory)
    local path = directory .. "/metadata.json"

    if vim.fn.filereadable(path) ~= 1 then
        return nil
    end

    local ok, metadata = pcall(function()
        local content = table.concat(
            vim.fn.readfile(path), "\n"
        )

        return vim.json.decode(content)
    end)

    if not ok or type(metadata) ~= "table" then
        return nil
    end

    if type(metadata.kind) ~= "table"
        or type(metadata.benchmark) ~= "string"
        or type(metadata.created_at) ~= "number"
        or type(metadata.profile) ~= "string"
        or type(metadata.binary) ~= "string"
        or type(metadata.cwd) ~= "string"
    then
        return nil
    end

    metadata.directory = directory

    if vim.fn.filereadable(metadata.profile) ~= 1
        or vim.fn.filereadable(metadata.binary) ~= 1
    then
        return nil
    end

    return metadata
end

function M.list(path)
    local directory = get_project_directory(path)
    local profiles = {}

    if vim.fn.isdirectory(directory) ~= 1 then
        return profiles
    end

    for name, kind in vim.fs.dir(directory) do
        if kind == "directory" then
            local profile = read_metadata(
                directory .. "/" .. name
            )

            if profile then
                table.insert(profiles, profile)
            end
        end
    end

    table.sort(profiles, function(a, b)
        return a.created_at > b.created_at
    end)

    return profiles
end

-- Formatting

local function format_size(bytes)
    if bytes >= 1024 ^ 3 then
        return string.format(
            "%.2f GB", bytes / 1024 ^ 3
        )
    end

    if bytes >= 1024 ^ 2 then
        return string.format(
            "%.2f MB", bytes / 1024 ^ 2
        )
    end

    if bytes >= 1024 then
        return string.format(
            "%.2f KB", bytes / 1024
        )
    end

    return bytes .. " B"
end

local function get_size(profile)
    return math.max(
        0, vim.fn.getfsize(profile.binary)
    ) + math.max(
        0, vim.fn.getfsize(profile.profile)
    )
end

-- Picker

local function select_profile(title, callback)
    local profiles = M.list()

    if #profiles == 0 then
        notify(
            "No saved profiles in this project",
            vim.log.levels.WARN
        )

        return
    end

    local items = {}

    for i, profile in ipairs(profiles) do
        local date = os.date(
            "%Y-%m-%d %H:%M:%S",
            profile.created_at
        )

        table.insert(items, {
            idx = i,
            text = profile.benchmark
                .. " "
                .. profile.kind.name
                .. " "
                .. date,
            profile = profile,
            date = date,
            size = format_size(get_size(profile)),
        })
    end

    Snacks.picker({
        title = title,
        items = items,

        layout = {
            preset = "select",
        },

        format = function(item)
            return {
                {
                    item.date .. "  ",
                    "Comment",
                },
                {
                    string.format(
                        "%-15s",
                        item.profile.kind.name
                    ),
                    "Title",
                },
                {
                    item.profile.benchmark .. "  ",
                    "Normal",
                },
                {
                    item.size,
                    "Comment",
                },
            }
        end,

        confirm = function(picker, item)
            picker:close()

            if item then
                callback(item.profile)
            end
        end,
    })
end

-- Public actions

function M.open()
    select_profile(
        "Pprof History",
        function(profile)
            require("pprof").analyze(profile)
        end
    )
end

function M.delete()
    select_profile(
        "Delete Profile",
        function(profile)
            local answer = vim.fn.confirm(
                "Delete profile?\n\n"
                    .. profile.benchmark
                    .. "\n"
                    .. profile.kind.name,
                "&Yes\n&No",
                2
            )

            if answer ~= 1 then
                return
            end

            local result = vim.fn.delete(
                profile.directory,
                "rf"
            )

            if result == 0 then
                notify("Profile deleted")
            else
                notify(
                    "Cannot delete profile",
                    vim.log.levels.ERROR
                )
            end
        end
    )
end

function M.delete_all()
    local directory = get_project_directory()

    if vim.fn.isdirectory(directory) ~= 1 then
        notify("No saved profiles")
        return
    end

    local profiles = M.list()
    local bytes = 0

    for _, profile in ipairs(profiles) do
        bytes = bytes + get_size(profile)
    end

    local answer = vim.fn.confirm(
        "Delete all profiles in this project?\n\n"
            .. "Valid profiles: " .. #profiles
            .. "\n"
            .. "Profile size: " .. format_size(bytes)
            .. "\n\n"
            .. "This cannot be undone.",
        "&Yes\n&No",
        2
    )

    if answer ~= 1 then
        return
    end

    local result = vim.fn.delete(directory, "rf")

    if result == 0 then
        notify("All project profiles deleted")
    else
        notify(
            "Cannot delete profiles",
            vim.log.levels.ERROR
        )
    end
end

function M.cleanup(path, protected_directory)
    local config = require("pprof_config").load()

    if not config.auto_cleanup then
        return
    end

    local profiles = M.list(path)

    local now = os.time()
    local remaining = #profiles
    local deleted = 0
    local failed = 0
    local freed = 0

    -- Oldest profiles first
    for i = #profiles, 1, -1 do
        local profile = profiles[i]

        local expired =
            config.retention_days > 0
            and now - profile.created_at
                > config.retention_days * 86400

        local overflow =
            config.max_profiles > 0
            and remaining > config.max_profiles

        local protected =
            profile.directory == protected_directory

        if not protected and (expired or overflow) then
            local size = get_size(profile)

            local result = vim.fn.delete(
                profile.directory,
                "rf"
            )

            if result == 0 then
                deleted = deleted + 1
                remaining = remaining - 1
                freed = freed + size
            else
                failed = failed + 1
            end
        end
    end

    if deleted > 0 then
        notify(
            "Removed " .. deleted
                .. " old profiles; freed "
                .. format_size(freed)
        )
    end

    if failed > 0 then
        notify(
            "Cannot remove " .. failed
                .. " profiles",
            vim.log.levels.WARN
        )
    end
end

return M
