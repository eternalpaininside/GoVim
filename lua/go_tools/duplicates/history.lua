local M = {}

local uv = vim.uv or vim.loop

local base_directory = vim.fn.stdpath("data")
    .. "/duplicates/history"

local VERSION = 1

local function normalize(root)
    return vim.fs.normalize(
        vim.fn.fnamemodify(root, ":p")
    )
end

function M.directory(root)
    return base_directory
        .. "/"
        .. vim.fn.sha256(normalize(root))
end

function M.setup(options)
    options = options or {}

    if options.directory then
        base_directory = options.directory
    end
end

local function valid_id(id)
    return type(id) == "string"
        and id:match("^%d+%-%d+$") ~= nil
end

local function snapshot_path(root, id)
    assert(valid_id(id), "Invalid snapshot ID")

    return M.directory(root)
        .. "/"
        .. id
        .. ".json"
end

local function write(path, data)
    local ok, content = pcall(
        vim.json.encode,
        data
    )

    if not ok then
        return nil, content
    end

    vim.fn.mkdir(vim.fs.dirname(path), "p")

    local temporary = path
        .. "."
        .. tostring(uv.hrtime())
        .. ".tmp"

    local file, err = io.open(temporary, "wb")

    if not file then
        return nil, err
    end

    local written, write_error =
        file:write(content)

    local closed, close_error = file:close()

    if not written or not closed then
        os.remove(temporary)

        return nil, write_error or close_error
    end

    local renamed, rename_error =
        os.rename(temporary, path)

    if not renamed then
        os.remove(temporary)

        return nil, rename_error
    end

    return true
end

local function read(path)
    local file, err = io.open(path, "rb")

    if not file then
        return nil, err
    end

    local content = file:read("*a")
    file:close()

    local ok, data = pcall(
        vim.json.decode,
        content
    )

    if not ok or type(data) ~= "table" then
        return nil, "Invalid snapshot"
    end

    if data.version ~= VERSION then
        return nil, "Unsupported snapshot version"
    end

    return data
end

local function git_command(root, arguments)
    local command = {
        "git",
        "-C",
        root,
    }

    vim.list_extend(command, arguments)

    local ok, process = pcall(
        vim.system,
        command,
        { text = true }
    )

    if not ok then
        return nil
    end

    local result = process:wait(2000)

    if result.code ~= 0 then
        return nil
    end

    return vim.trim(result.stdout or "")
end

function M.git(root)
    return {
        branch = git_command(root, {
            "rev-parse",
            "--abbrev-ref",
            "HEAD",
        }),

        commit = git_command(root, {
            "rev-parse",
            "HEAD",
        }),
    }
end

local function compact_file(file)
    return {
        path = file.relative_path or file.path,

        package = file.package,

        total_lines = file.total_lines,
        total_tokens = file.total_tokens,

        duplicated_lines = file.duplicated_lines,
        duplicated_tokens = file.duplicated_tokens,

        density = file.density,
        token_density = file.token_density,

        group_count = file.group_count,
        occurrence_count = file.occurrence_count,
    }
end

local function compact_occurrence(occurrence)
    return {
        path = occurrence.relative_path
            or occurrence.path,

        row = occurrence.row,
        col = occurrence.col,

        end_row = occurrence.end_row,
        end_col = occurrence.end_col,

        line_count = occurrence.line_count,
        token_count = occurrence.token_count,
    }
end

local function compact_group(group)
    local occurrences = {}

    for _, occurrence in ipairs(group.occurrences) do
        table.insert(
            occurrences,
            compact_occurrence(occurrence)
        )
    end

    return {
        id = group.id,
        kind = group.kind,

        occurrence_count = group.occurrence_count,
        pair_count = group.pair_count,

        min_similarity = group.min_similarity,
        max_similarity = group.max_similarity,
        average_similarity = group.average_similarity,

        min_tokens = group.min_tokens,
        max_tokens = group.max_tokens,

        occurrences = occurrences,
    }
end

function M.compact(result)
    local stats = result.statistics

    assert(stats, "Statistics are required")

    local snapshot = {
        total_files = stats.total_files,
        affected_files = stats.affected_files,
        skipped_files = stats.skipped_files,

        total_lines = stats.total_lines,
        total_tokens = stats.total_tokens,

        duplicated_lines = stats.duplicated_lines,
        duplicated_tokens = stats.duplicated_tokens,

        density = stats.density,
        token_density = stats.token_density,

        group_count = stats.group_count,
        pair_count = stats.pair_count,
        occurrence_count = stats.occurrence_count,

        average_similarity = stats.average_similarity,

        kinds = vim.deepcopy(stats.kinds),

        files = {},
        packages = vim.deepcopy(stats.packages or {}),
        groups = {},
    }

    for _, file in ipairs(stats.files or {}) do
        table.insert(
            snapshot.files,
            compact_file(file)
        )
    end

    for _, group in ipairs(result.groups or {}) do
        table.insert(
            snapshot.groups,
            compact_group(group)
        )
    end

    return snapshot
end

function M.save(root, result, options)
    options = options or {}

    root = normalize(root)

    local timestamp = options.timestamp or os.time()

    local id = string.format(
        "%d-%s",
        timestamp,
        tostring(uv.hrtime()):gsub("%D", "")
    )

    local snapshot = {
        version = VERSION,

        id = id,
        root = root,

        timestamp = timestamp,
		project_hash = result.project_hash,

        name = options.name
            or os.date(
                "%Y-%m-%d %H:%M:%S",
                timestamp
            ),

        git = options.git or M.git(root),

        settings = vim.deepcopy(
            options.settings or {}
        ),

        data = M.compact(result),
    }

    local ok, err = write(
        snapshot_path(root, id),
        snapshot
    )

    if not ok then
        return nil, err
    end

    return snapshot
end

function M.load(root, id)
    local data, err = read(
        snapshot_path(root, id)
    )

    if not data then
        return nil, err
    end

    if data.root ~= normalize(root)
        or data.id ~= id then

        return nil, "Snapshot identity mismatch"
    end

    return data
end

function M.list(root)
    local result = {}

    local directory = M.directory(root)

    local handle = uv.fs_scandir(directory)

    if not handle then
        return result
    end

    while true do
        local name, kind =
            uv.fs_scandir_next(handle)

        if not name then
            break
        end

        local id = name:match(
            "^(%d+%-%d+)%.json$"
        )

        if kind == "file" and id then
            local snapshot = M.load(root, id)

            if snapshot then
                local data = snapshot.data

                table.insert(result, {
                    id = snapshot.id,
                    root = snapshot.root,

                    name = snapshot.name,
                    timestamp = snapshot.timestamp,
					project_hash = snapshot.project_hash,

                    git = snapshot.git,

                    density = data.density,
                    token_density = data.token_density,

                    group_count = data.group_count,
                    duplicated_lines = data.duplicated_lines,
                    duplicated_tokens = data.duplicated_tokens,
                })
            end
        end
    end

    table.sort(result, function(a, b)
        if a.timestamp ~= b.timestamp then
            return a.timestamp > b.timestamp
        end

        return a.id > b.id
    end)

    return result
end

function M.rename(root, id, name)
    if type(name) ~= "string"
        or vim.trim(name) == "" then

        return nil, "Invalid snapshot name"
    end

    local snapshot, err = M.load(root, id)

    if not snapshot then
        return nil, err
    end

    snapshot.name = vim.trim(name)

    return write(
        snapshot_path(root, id),
        snapshot
    )
end

function M.delete(root, id)
    return os.remove(
        snapshot_path(root, id)
    )
end

function M.cleanup(root, options)
    options = options or {}

    local maximum = options.max_snapshots or 0
    local retention = options.retention_days or 0

    local now = options.now or os.time()

    local removed = 0
    local errors = {}

    local kept = 0

    for _, entry in ipairs(M.list(root)) do
        local expired = retention > 0
            and now - entry.timestamp
                > retention * 86400

        local overflow = maximum > 0
            and kept >= maximum

        if expired or overflow then
            local ok, err = M.delete(
                root,
                entry.id
            )

            if ok then
                removed = removed + 1
            else
                table.insert(errors, {
                    id = entry.id,
                    message = err,
                })
            end
        else
            kept = kept + 1
        end
    end

    return {
        removed = removed,
        errors = errors,
    }
end

function M.should_save(root, project_hash)
    if type(project_hash) ~= "string" then
        return false
    end

    local entries = M.list(root)

    local latest = entries[1]

    if not latest then
        return true
    end

    return latest.project_hash ~= project_hash
end

return M
