local M = {}

local normalizer = require(
    "go_tools.duplicates.engine.normalizer"
)

local fingerprint = require(
    "go_tools.duplicates.engine.fingerprint"
)

local defaults = {
    mode = "structural",
    min_tokens = 30,
    min_lines = 5,

    ignore_comments = false,

    normalize_identifiers = true,
    normalize_literals = true,

    preserve_builtin_types = true,
    preserve_builtin_functions = true,

    allow_same_file = true,
}

local function get_options(options)
    local result = vim.tbl_extend(
        "force",
        defaults,
        options or {}
    )

    assert(
        result.mode == "exact"
            or result.mode == "structural",
        "Invalid detection mode"
    )

    assert(
        type(result.min_tokens) == "number"
            and result.min_tokens >= 1
            and result.min_tokens % 1 == 0,
        "Invalid minimum token count"
    )

    assert(
        type(result.min_lines) == "number"
            and result.min_lines >= 1
            and result.min_lines % 1 == 0,
        "Invalid minimum line count"
    )

    return result
end

local function prepare(file, options)
    local tokens = {}
    local original_indices = {}

    for index, token in ipairs(file.tokens) do
        if not (
            options.ignore_comments
            and token.kind == "comment"
        ) then
            table.insert(tokens, token)
            table.insert(original_indices, index)
        end
    end

    local exact = normalizer.exact(
        tokens,
        options
    )

    local exact_keys = normalizer.keys(exact)

    local keys = {}

    if options.mode == "exact" then
        keys = exact_keys
    else
        local normalized = normalizer.structural(
            tokens,
            options
        )

        for index, token in ipairs(normalized) do
            if token.identifier
                and token.normalized then

                keys[index] =
                    "identifier:" .. token.kind
            else
                keys[index] = token.key
            end
        end
    end

    return {
        path = file.path,

        relative_path =
            file.relative_path or file.path,

        tokens = tokens,
        original_indices = original_indices,

        keys = keys,
        exact_keys = exact_keys,

        fingerprints = fingerprint.build(
            keys,
            options.min_tokens
        ),
    }
end

local function ranges_equal(
    left,
    left_first,
    right,
    right_first,
    length,
    options
)
    if not fingerprint.equal_ranges(
        left.keys,
        left_first,
        right.keys,
        right_first,
        length
    ) then
        return false
    end

    if options.mode == "exact" then
        return true
    end

    local a = normalizer.structural(
        left.tokens,
        options,
        left_first,
        left_first + length - 1
    )

    local b = normalizer.structural(
        right.tokens,
        options,
        right_first,
        right_first + length - 1
    )

    return normalizer.equal(a, b)
end

local function overlaps(
    left,
    left_first,
    right,
    right_first,
    length
)
    if left.path ~= right.path then
        return false
    end

    local left_last =
        left_first + length - 1

    local right_last =
        right_first + length - 1

    return left_first <= right_last
        and right_first <= left_last
end

local function can_compare(
    left,
    left_first,
    right,
    right_first,
    length,
    options
)
    if left_first < 1
        or right_first < 1 then
        return false
    end

    if left_first + length - 1 > #left.tokens
        or right_first + length - 1 > #right.tokens then
        return false
    end

    if left.path == right.path then
        if not options.allow_same_file then
            return false
        end

        if overlaps(
            left,
            left_first,
            right,
            right_first,
            length
        ) then
            return false
        end
    end

    return true
end

local function expand(
    left,
    left_first,
    right,
    right_first,
    length,
    options
)
    local function matches(a, b, count)
        return can_compare(
            left,
            a,
            right,
            b,
            count,
            options
        ) and ranges_equal(
            left,
            a,
            right,
            b,
            count,
            options
        )
    end

    while matches(
        left_first - 1,
        right_first - 1,
        length + 1
    ) do
        left_first = left_first - 1
        right_first = right_first - 1
        length = length + 1
    end

    while matches(
        left_first,
        right_first,
        length + 1
    ) do
        length = length + 1
    end

    return left_first, right_first, length
end

local function occurrence(file, first, length)
    local last = first + length - 1

    local start_token = file.tokens[first]
    local end_token = file.tokens[last]

    local last_row = end_token.end_row

    if end_token.end_col == 0
        and last_row > start_token.row then
        last_row = last_row - 1
    end

    return {
        path = file.path,
        relative_path = file.relative_path,

        first_token = file.original_indices[first],
        last_token = file.original_indices[last],

        row = start_token.row,
        col = start_token.col,

        end_row = end_token.end_row,
        end_col = end_token.end_col,

        line_count = last_row
            - start_token.row + 1,

        token_count = length,
    }
end

local function pair_key(left, right)
    return vim.json.encode({
        left.path,
        left.first_token,
        left.last_token,

        right.path,
        right.first_token,
        right.last_token,
    })
end

local function classify(
    left,
    left_first,
    right,
    right_first,
    length
)
    if fingerprint.equal_ranges(
        left.exact_keys,
        left_first,
        right.exact_keys,
        right_first,
        length
    ) then
        return "exact"
    end

    return "structural"
end

local function sort_pairs(a, b)
    if a.token_count ~= b.token_count then
        return a.token_count > b.token_count
    end

    if a.left.path ~= b.left.path then
        return a.left.path < b.left.path
    end

    if a.left.first_token
        ~= b.left.first_token then

        return a.left.first_token
            < b.left.first_token
    end

    if a.right.path ~= b.right.path then
        return a.right.path < b.right.path
    end

    return a.right.first_token
        < b.right.first_token
end

function M.detect(files, options)
    options = get_options(options)

    local prepared = {}
    local index = {}
    local seen = {}

    local result = {
        pairs = {},

        files = 0,
        tokens = 0,
        fingerprints = 0,

        candidates = 0,
        verified = 0,

        skipped = 0,
    }

    local paths = {}

    for _, file in ipairs(files) do
        assert(
            type(file.path) == "string",
            "File path is required"
        )

        assert(
            type(file.tokens) == "table",
            "File tokens are required"
        )

        assert(
            not paths[file.path],
            "Duplicate input path: " .. file.path
        )

        paths[file.path] = true

        if file.has_errors then
            result.skipped = result.skipped + 1
        else
            local data = prepare(file, options)

            table.insert(prepared, data)

            result.files = result.files + 1

            result.tokens = result.tokens
                + #data.tokens

            result.fingerprints =
                result.fingerprints
                + #data.fingerprints
        end
    end

    table.sort(prepared, function(a, b)
        return a.path < b.path
    end)

    for _, file in ipairs(prepared) do
        for _, current in ipairs(file.fingerprints) do
            local bucket = index[current.hash]

            if not bucket then
                bucket = {}
                index[current.hash] = bucket
            end

            for _, candidate in ipairs(bucket) do
                local left = candidate.file
                local right = file

                local left_first = candidate.first
                local right_first = current.first

                local length = options.min_tokens

                if can_compare(
                    left,
                    left_first,
                    right,
                    right_first,
                    length,
                    options
                ) then
                    result.candidates =
                        result.candidates + 1

                    if ranges_equal(
                        left,
                        left_first,
                        right,
                        right_first,
                        length,
                        options
                    ) then
                        result.verified =
                            result.verified + 1

                        local a, b, count = expand(
                            left,
                            left_first,
                            right,
                            right_first,
                            length,
                            options
                        )

                        local left_occurrence =
                            occurrence(left, a, count)

                        local right_occurrence =
                            occurrence(right, b, count)

                        if left_occurrence.line_count
                            >= options.min_lines
                            and right_occurrence.line_count
                                >= options.min_lines then

                            local key = pair_key(
                                left_occurrence,
                                right_occurrence
                            )

                            if not seen[key] then
                                seen[key] = true

                                table.insert(
                                    result.pairs,
                                    {
                                        kind = classify(
                                            left,
                                            a,
                                            right,
                                            b,
                                            count
                                        ),

                                        similarity = 1,

                                        token_count = count,

                                        left = left_occurrence,
                                        right = right_occurrence,
                                    }
                                )
                            end
                        end
                    end
                end
            end

            table.insert(bucket, {
                file = file,
                first = current.first,
            })
        end
    end

    table.sort(result.pairs, sort_pairs)

    return result
end

return M
