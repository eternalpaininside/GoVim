local M = {}

local tokenizer = require(
    "go_tools.duplicates.tokenizer"
)

local scanner = require(
    "go_tools.duplicates.scanner"
)

local VERSION = 1

local function line_count(source)
    if source == "" then
        return 0
    end

    local _, count = source:gsub("\n", "")

    if source:sub(-1) ~= "\n" then
        count = count + 1
    end

    return count
end

local function signature(file, options)
    local mtime = file.mtime or {}

    return vim.json.encode({
        VERSION,
        file.size or 0,
        mtime.sec or 0,
        mtime.nsec or 0,

        options.ignore_comments == true,
    })
end

local function new_metrics()
    return {
        hits = 0,
        misses = 0,
        invalidated = 0,
        evicted = 0,
        removed = 0,
        errors = 0,
    }
end

function M.new(options)
    options = options or {}

    local entries = {}

    local enabled = options.enabled ~= false

    local max_entries =
        options.max_entries or 2000

    local max_tokens =
        options.max_tokens or 250000

    local clock = 0
    local entry_count = 0
    local token_count = 0

    local metrics = new_metrics()

    local cache = {}

    local function remove(path)
        local entry = entries[path]

        if not entry then
            return false
        end

        entry_count = entry_count - 1

        token_count = token_count
            - #entry.data.tokens

        entries[path] = nil

        return true
    end

    local function touch(entry)
        clock = clock + 1
        entry.access = clock
    end

    local function evict()
        while entry_count > max_entries
            or token_count > max_tokens do

            local oldest_path
            local oldest_access = math.huge

            for path, entry in pairs(entries) do
                if entry.access < oldest_access then
                    oldest_path = path
                    oldest_access = entry.access
                end
            end

            if not oldest_path then
                break
            end

            remove(oldest_path)

            metrics.evicted = metrics.evicted + 1
        end
    end

    function cache.get(file, tokenize_options)
        tokenize_options = tokenize_options or {}

        local key = signature(
            file,
            tokenize_options
        )

        local entry = entries[file.path]

        if enabled and entry then
            if entry.signature == key then
                touch(entry)

                metrics.hits = metrics.hits + 1

                return entry.data, true
            end

            remove(file.path)

            metrics.invalidated =
                metrics.invalidated + 1
        end

        metrics.misses = metrics.misses + 1

        local source, read_error =
            scanner.read(file.path)

        if not source then
            metrics.errors = metrics.errors + 1

            return nil, false, read_error
        end

        local parsed, parse_error =
            tokenizer.tokenize(
                source,
                tokenize_options
            )

        if not parsed then
            metrics.errors = metrics.errors + 1

            return nil, false, parse_error
        end

        parsed.path = file.path

        parsed.relative_path =
            file.relative_path or file.path

        parsed.directory = file.directory

        parsed.line_count = line_count(source)

        parsed.size = file.size
		parsed.content_hash = vim.fn.sha256(source)

        -- Не удерживаем исходный текст.
        parsed.source = nil

        if enabled
            and not parsed.has_errors
            and #parsed.tokens <= max_tokens
            and max_entries > 0 then

            entry = {
                signature = key,
                data = parsed,
            }

            touch(entry)

            entries[file.path] = entry

            entry_count = entry_count + 1

            token_count = token_count
                + #parsed.tokens

            evict()
        end

        return parsed, false
    end

    function cache.invalidate(path)
        if remove(path) then
            metrics.invalidated =
                metrics.invalidated + 1

            return true
        end

        return false
    end

    function cache.prune(files)
        local active = {}

        for _, file in ipairs(files) do
            active[file.path] = true
        end

        local removed = {}

        for path in pairs(entries) do
            if not active[path] then
                table.insert(removed, path)
            end
        end

        for _, path in ipairs(removed) do
            remove(path)

            metrics.removed =
                metrics.removed + 1
        end

        return #removed
    end

    function cache.scan(files, tokenize_options)
        local result = {
            files = {},
            errors = {},

            cached = 0,
            parsed = 0,
            invalid = 0,
        }

        cache.prune(files)

        for _, file in ipairs(files) do
            local data, hit, err = cache.get(
                file,
                tokenize_options
            )

            if data then
                table.insert(result.files, data)

                if hit then
                    result.cached =
                        result.cached + 1
                else
                    result.parsed =
                        result.parsed + 1
                end

                if data.has_errors then
                    result.invalid =
                        result.invalid + 1
                end
            else
                table.insert(result.errors, {
                    path = file.path,
                    message = err,
                })
            end
        end

        return result
    end

    function cache.clear()
        entries = {}

        entry_count = 0
        token_count = 0
        clock = 0
    end

    function cache.reset_metrics()
        metrics = new_metrics()
    end

    function cache.stats()
        local result = vim.deepcopy(metrics)

        result.entries = entry_count
        result.tokens = token_count

        local requests =
            result.hits + result.misses

        result.hit_rate = requests > 0
            and result.hits / requests * 100
            or 0

        return result
    end

    function cache.set_enabled(value)
        enabled = value == true

        if not enabled then
            cache.clear()
        end
    end

    function cache.is_enabled()
        return enabled
    end

    return cache
end

return M
