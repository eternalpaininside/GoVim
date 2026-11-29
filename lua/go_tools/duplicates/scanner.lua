local M = {}

local uv = vim.uv

local defaults = {
    ignore_tests = true,
    ignore_generated = true,
    ignore_vendor = true,
    ignore_hidden = true,
    excluded_directories = {},
    excluded_files = {},
}

local function normalize(path)
    return vim.fs.normalize(
        vim.fn.fnamemodify(path, ":p")
    )
end

local function relative_path(root, path)
    local prefix = root == "/" and "/" or root .. "/"

    if path:sub(1, #prefix) == prefix then
        return path:sub(#prefix + 1)
    end

    return path
end

local function excluded(name, relative, entries)
    for _, entry in ipairs(entries) do
        if entry == name or entry == relative then
            return true
        end
    end

    return false
end

function M.find_root(path)
    path = normalize(
        path or vim.fn.getcwd()
    )

    local stat = uv.fs_stat(path)

    if stat and stat.type == "file" then
        path = vim.fs.dirname(path)
    end

    local markers = vim.fs.find(
        { "go.mod", "go.work" },
        {
            path = path,
            upward = true,
            type = "file",
        }
    )

    if #markers > 0 then
        return vim.fs.dirname(markers[1])
    end

    return nil, "Go project root not found"
end

function M.read(path)
    local file, err = io.open(path, "rb")

    if not file then
        return nil, err
    end

    local content, read_error = file:read("*a")

    file:close()

    if not content then
        return nil, read_error
    end

    return content
end

function M.is_generated(content)
    for line in (content .. "\n"):gmatch("(.-)\n") do
        line = line:gsub("\r$", "")

        if line:match("^package%s+") then
            return false
        end

        if line:match(
            "^// Code generated .* DO NOT EDIT%.$"
        ) then
            return true
        end
    end

    return false
end

local function ignore_directory(
    name,
    relative,
    options
)
    if name == ".git" then
        return true
    end

    if options.ignore_hidden
        and name:sub(1, 1) == "." then
        return true
    end

    if options.ignore_vendor and name == "vendor" then
        return true
    end

    return excluded(
        name,
        relative,
        options.excluded_directories
    )
end

local function ignore_file(
    name,
    relative,
    options
)
    if not name:match("%.go$") then
        return true
    end

    if options.ignore_hidden
        and name:sub(1, 1) == "." then
        return true
    end

    if options.ignore_tests
        and name:match("_test%.go$") then
        return true
    end

    return excluded(
        name,
        relative,
        options.excluded_files
    )
end

function M.scan(root, options)
    root = normalize(root)

    options = vim.tbl_deep_extend(
        "force",
        vim.deepcopy(defaults),
        options or {}
    )

    local stat = uv.fs_stat(root)

    if not stat or stat.type ~= "directory" then
        return nil, "Invalid project root: " .. root
    end

    local result = {
        root = root,
        files = {},
        skipped = 0,
        errors = {},
    }

    local function add_error(path, message)
        table.insert(result.errors, {
            path = path,
            message = tostring(message),
        })
    end

    local function add_file(path, relative)
        local file_stat, err = uv.fs_stat(path)

        if not file_stat then
            add_error(relative, err)
            return
        end

        if options.ignore_generated then
            local content, read_error = M.read(path)

            if not content then
                add_error(relative, read_error)
                return
            end

            if M.is_generated(content) then
                result.skipped = result.skipped + 1
                return
            end
        end

        table.insert(result.files, {
            path = path,
            relative_path = relative,
            directory = vim.fs.dirname(relative),
            size = file_stat.size,
            mtime = {
                sec = file_stat.mtime.sec,
                nsec = file_stat.mtime.nsec,
            },
        })
    end

    local function walk(directory)
        local handle, err = uv.fs_scandir(directory)

        if not handle then
            add_error(directory, err)
            return
        end

        while true do
            local name, kind = uv.fs_scandir_next(handle)

            if not name then
                break
            end

            local path = vim.fs.joinpath(
                directory,
                name
            )

            local relative = relative_path(root, path)

            if not kind then
                local entry = uv.fs_lstat(path)
                kind = entry and entry.type
            end

            if kind == "directory" then
                if not ignore_directory(
                    name,
                    relative,
                    options
                ) then
                    walk(path)
                end
            elseif kind == "file" then
                if not ignore_file(
                    name,
                    relative,
                    options
                ) then
                    add_file(path, relative)
                elseif name:match("%.go$") then
                    result.skipped = result.skipped + 1
                end
            end
        end
    end

    walk(root)

    table.sort(result.files, function(a, b)
        return a.relative_path < b.relative_path
    end)

    return result
end

return M
