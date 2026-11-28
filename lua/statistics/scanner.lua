local M = {}

local analyzer = require("go_tools.statistics.analyzer")
local languages = require("go_tools.statistics.languages")

local caches = {}

local function read_file(path)
    local fd, err = vim.uv.fs_open(path, "r", 438)

    if not fd then
        return nil, err
    end

    local stat = vim.uv.fs_fstat(fd)

    if not stat then
        vim.uv.fs_close(fd)
        return nil, "Cannot stat file"
    end

    local source, read_error =
        vim.uv.fs_read(fd, stat.size, 0)

    vim.uv.fs_close(fd)

    return source, read_error
end

local function fingerprint(stat)
    return table.concat({
        analyzer.version,
        stat.size,
        stat.mtime.sec,
        stat.mtime.nsec,
        stat.ctime.sec,
        stat.ctime.nsec,
        stat.ino,
    }, ":")
end

local function excluded(path, language, options)
    local parts = vim.split(path, "/", {
        plain = true,
    })

    for i = 1, #parts - 1 do
        local directory = parts[i]

        if directory == ".git" then
            return true
        end

        if directory == "vendor"
            and not options.include_vendor then
            return true
        end

        if vim.tbl_contains(
            options.excluded_directories,
            directory
        ) then
            return true
        end
    end

    local extension = path:match("%.([^./]+)$")

    if extension and vim.tbl_contains(
        options.excluded_extensions,
        extension:lower()
    ) then
        return true
    end

    if not options.include_tests
        and path:match("_test%.go$") then
        return true
    end

    if not options.include_documentation
        and languages.is_documentation(language) then
        return true
    end

    if not options.include_configuration
        and languages.is_configuration(language) then
        return true
    end

    return false
end

function M.get_root()
    local path = vim.api.nvim_buf_get_name(0)

    if path == "" or vim.bo.buftype ~= "" then
        path = vim.fn.getcwd()
    end

    local root = vim.fs.root(path, "go.mod")
        or vim.fs.root(path, ".git")

    if root then
        return vim.uv.fs_realpath(root) or root
    end

    return nil
end

function M.clear(root)
    if root then
        caches[root] = nil
    else
        caches = {}
    end
end

function M.scan(root, options, callback, progress)
    if vim.fn.executable("rg") ~= 1 then
        callback(nil, "ripgrep is not installed")
        return
    end

    local args = {
        "rg",
        "--files",
        "--null",
        "-g", "!.git/**",
        "-g", "!**/.git/**",
    }

    if options.include_hidden then
        table.insert(args, "--hidden")
    end

    if not options.respect_gitignore then
        table.insert(args, "--no-ignore")
    end

    if not options.include_vendor then
        vim.list_extend(args, {
            "-g", "!vendor/**",
            "-g", "!**/vendor/**",
        })
    end

    local ok, err = pcall(function()
        vim.system(args, {
            cwd = root,
        }, function(process)
            vim.schedule(function()
                if process.code ~= 0
                    and process.code ~= 1 then

                    callback(nil, process.stderr)
                    return
                end

                local paths = vim.split(
                    process.stdout or "",
                    "\0",
                    {
                        plain = true,
                        trimempty = true,
                    }
                )

                local previous = caches[root] or {}
                local current = {}
                local files = {}

                local report = {
                    scanned = 0,
                    cached = 0,
                    skipped = 0,
                    errors = {},
                }

                local index = 1
                local batch_size =
                    tonumber(options.batch_size) or 25

                local function process_file(relative)
                    local language =
                        languages.detect(relative)

                    if not language or excluded(
                        relative, language, options
                    ) then
                        report.skipped =
                            report.skipped + 1
                        return
                    end

                    local path = vim.fs.joinpath(
                        root, relative
                    )

                    local stat = vim.uv.fs_stat(path)

                    if not stat or stat.type ~= "file" then
                        report.skipped =
                            report.skipped + 1
                        return
                    end

                    local signature = fingerprint(stat)
                    local cached = previous[relative]

                    local result

                    if options.incremental
                        and cached
                        and cached.signature == signature then

                        result = cached.result
                        report.cached = report.cached + 1
                    else
                        local source, read_error =
                            read_file(path)

                        if not source then
                            error(read_error or "Read failed")
                        end

                        if source:find("\0", 1, true) then
                            report.skipped =
                                report.skipped + 1
                            return
                        end

                        result = analyzer.analyze(
                            relative,
                            source,
                            language
                        )

                        report.scanned =
                            report.scanned + 1
                    end

                    current[relative] = {
                        signature = signature,
                        result = result,
                    }

                    if result.generated
                        and not options.include_generated then

                        report.skipped =
                            report.skipped + 1
                        return
                    end

                    table.insert(files, result)
                end

                local function batch()
                    local last = math.min(
                        #paths,
                        index + batch_size - 1
                    )

                    while index <= last do
                        local relative = paths[index]

                        local success, failure = pcall(
                            process_file,
                            relative
                        )

                        if not success then
                            table.insert(report.errors, {
                                path = relative,
                                message = tostring(failure),
                            })
                        end

                        index = index + 1
                    end

                    if progress then
                        progress(index - 1, #paths)
                    end

                    if index <= #paths then
                        vim.schedule(batch)
                        return
                    end

                    caches[root] = current

                    table.sort(files, function(a, b)
                        return a.path < b.path
                    end)

                    callback(files, nil, report)
                end

                batch()
            end)
        end)
    end)

    if not ok then
        callback(nil, tostring(err))
    end
end

return M
