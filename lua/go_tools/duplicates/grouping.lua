local M = {}

local kind_priority = {
    exact = 1,
    structural = 2,
    similar = 3,
}

function M.occurrence_key(occurrence)
    return vim.json.encode({
        occurrence.path,
        occurrence.first_token,
        occurrence.last_token,
    })
end

function M.pair_key(pair)
    local a = M.occurrence_key(pair.left)
    local b = M.occurrence_key(pair.right)

    if a > b then
        a, b = b, a
    end

    return vim.json.encode({ a, b })
end

local function occurrence_less(a, b)
    if a.path ~= b.path then
        return a.path < b.path
    end

    if a.first_token ~= b.first_token then
        return a.first_token < b.first_token
    end

    return a.last_token < b.last_token
end

local function pair_less(a, b)
    if a.similarity ~= b.similarity then
        return a.similarity > b.similarity
    end

    if a.token_count ~= b.token_count then
        return a.token_count > b.token_count
    end

    if a.kind ~= b.kind then
        return kind_priority[a.kind]
            < kind_priority[b.kind]
    end

    return M.pair_key(a) < M.pair_key(b)
end

function M.deduplicate(input)
    local index = {}

    for _, pair in ipairs(input) do
        local key = M.pair_key(pair)
        local existing = index[key]

        if not existing
            or pair_less(pair, existing) then
            index[key] = pair
        end
    end

    local result = {}

    for _, pair in pairs(index) do
        table.insert(result, pair)
    end

    table.sort(result, pair_less)

    return result
end

local function new_dsu()
    local parent = {}
    local size = {}

    local function add(key)
        if parent[key] == nil then
            parent[key] = key
            size[key] = 1
        end
    end

    local function find(key)
        add(key)

        local root = key

        while parent[root] ~= root do
            root = parent[root]
        end

        while parent[key] ~= key do
            local next_key = parent[key]
            parent[key] = root
            key = next_key
        end

        return root
    end

    local function union(a, b)
        a = find(a)
        b = find(b)

        if a == b then
            return
        end

        if size[a] < size[b] then
            a, b = b, a
        end

        parent[b] = a
        size[a] = size[a] + size[b]
    end

    return {
        add = add,
        find = find,
        union = union,
    }
end

local function build_group(input)
    local occurrences = {}
    local occurrence_index = {}

    local kind = "exact"

    local minimum = 1
    local maximum = 0
    local total = 0

    local min_tokens = math.huge
    local max_tokens = 0

    local function add(occurrence)
        local key = M.occurrence_key(occurrence)

        if occurrence_index[key] then
            return
        end

        occurrence_index[key] = true

        table.insert(occurrences, occurrence)

        min_tokens = math.min(
            min_tokens,
            occurrence.token_count
        )

        max_tokens = math.max(
            max_tokens,
            occurrence.token_count
        )
    end

    for _, pair in ipairs(input) do
        add(pair.left)
        add(pair.right)

        if kind_priority[pair.kind]
            > kind_priority[kind] then
            kind = pair.kind
        end

        minimum = math.min(
            minimum,
            pair.similarity
        )

        maximum = math.max(
            maximum,
            pair.similarity
        )

        total = total + pair.similarity
    end

    table.sort(occurrences, occurrence_less)

    return {
        kind = kind,

        occurrences = occurrences,
        pairs = input,

        occurrence_count = #occurrences,
        pair_count = #input,

        min_similarity = minimum,
        max_similarity = maximum,
        average_similarity = total / #input,

        min_tokens = min_tokens,
        max_tokens = max_tokens,
    }
end

local function equivalent_groups(input)
    local dsu = new_dsu()
    local components = {}

    for _, pair in ipairs(input) do
        dsu.union(
            M.occurrence_key(pair.left),
            M.occurrence_key(pair.right)
        )
    end

    for _, pair in ipairs(input) do
        local root = dsu.find(
            M.occurrence_key(pair.left)
        )

        components[root] =
            components[root] or {}

        table.insert(components[root], pair)
    end

    local result = {}

    for _, component in pairs(components) do
        table.insert(
            result,
            build_group(component)
        )
    end

    return result
end

local function similar_groups(input)
    local adjacency = {}
    local covered = {}
    local result = {}

    local function connect(a, b, pair)
        adjacency[a] = adjacency[a] or {}
        adjacency[a][b] = pair
    end

    for _, pair in ipairs(input) do
        local a = M.occurrence_key(pair.left)
        local b = M.occurrence_key(pair.right)

        connect(a, b, pair)
        connect(b, a, pair)
    end

    for _, seed in ipairs(input) do
        if not covered[M.pair_key(seed)] then
            local a = M.occurrence_key(seed.left)
            local b = M.occurrence_key(seed.right)

            local members = { a, b }
            local included = {
                [a] = true,
                [b] = true,
            }

            local candidates = {}

            for key in pairs(adjacency[a]) do
                if not included[key]
                    and adjacency[b][key] then

                    table.insert(candidates, key)
                end
            end

            table.sort(candidates)

            for _, candidate in ipairs(candidates) do
                local valid = true

                for _, member in ipairs(members) do
                    if not adjacency[member][candidate] then
                        valid = false
                        break
                    end
                end

                if valid then
                    table.insert(members, candidate)
                    included[candidate] = true
                end
            end

            local group_pairs = {}

            for i = 1, #members do
                for j = i + 1, #members do
                    local pair =
                        adjacency[members[i]][members[j]]

                    table.insert(group_pairs, pair)

                    covered[M.pair_key(pair)] = true
                end
            end

            table.sort(group_pairs, pair_less)

            table.insert(
                result,
                build_group(group_pairs)
            )
        end
    end

    return result
end

local function group_less(a, b)
    if a.max_tokens ~= b.max_tokens then
        return a.max_tokens > b.max_tokens
    end

    if a.occurrence_count ~= b.occurrence_count then
        return a.occurrence_count
            > b.occurrence_count
    end

    if a.kind ~= b.kind then
        return kind_priority[a.kind]
            < kind_priority[b.kind]
    end

    local function key(group)
        local keys = {}

        for _, occurrence in ipairs(group.occurrences) do
            table.insert(
                keys,
                M.occurrence_key(occurrence)
            )
        end

        return vim.json.encode(keys)
    end

    return key(a) < key(b)
end

function M.group(input)
    local unique = M.deduplicate(input)

    local equivalent = {}
    local similar = {}

    for _, pair in ipairs(unique) do
        if pair.kind == "similar" then
            table.insert(similar, pair)
        else
            table.insert(equivalent, pair)
        end
    end

    local result = equivalent_groups(equivalent)

    for _, group in ipairs(similar_groups(similar)) do
        table.insert(result, group)
    end

    table.sort(result, group_less)

    for index, group in ipairs(result) do
        group.id = index
    end

    return result
end

local function contains(outer, inner)
    return outer.path == inner.path
        and outer.first_token <= inner.first_token
        and outer.last_token >= inner.last_token
end

local function strictly_contains(outer, inner)
    return contains(outer, inner)
        and (
            outer.first_token < inner.first_token
            or outer.last_token > inner.last_token
        )
end

local function aligned_contains(
    outer_left,
    outer_right,
    inner_left,
    inner_right
)
    if not contains(outer_left, inner_left)
        or not contains(outer_right, inner_right) then
        return false
    end

    return inner_left.first_token
            - outer_left.first_token
        == inner_right.first_token
            - outer_right.first_token

        and inner_left.last_token
            - outer_left.first_token
        == inner_right.last_token
            - outer_right.first_token
end

function M.pair_contains(outer, inner)
    -- Similar может иметь вставки и удаления,
    -- поэтому соответствие позиций не гарантируется.
    if outer.kind == "similar"
        or inner.kind == "similar" then
        return false
    end

    -- Не скрываем Exact под Structural.
    if kind_priority[outer.kind]
        > kind_priority[inner.kind] then
        return false
    end

    local function check(a, b, c, d)
        return aligned_contains(a, b, c, d)
            and (
                strictly_contains(a, c)
                or strictly_contains(b, d)
            )
    end

    return check(
        outer.left,
        outer.right,
        inner.left,
        inner.right
    ) or check(
        outer.left,
        outer.right,
        inner.right,
        inner.left
    )
end

local function file_pair_key(pair)
    local a = pair.left.path
    local b = pair.right.path

    if a > b then
        a, b = b, a
    end

    return vim.json.encode({ a, b })
end

function M.remove_nested(input)
    local unique = M.deduplicate(input)

    table.sort(unique, function(a, b)
        if a.token_count ~= b.token_count then
            return a.token_count > b.token_count
        end

        return pair_less(a, b)
    end)

    local buckets = {}
    local result = {}
    local removed = 0

    for _, pair in ipairs(unique) do
        local key = file_pair_key(pair)

        buckets[key] = buckets[key] or {}

        local bucket = buckets[key]
        local nested = false

        for _, outer in ipairs(bucket) do
            if M.pair_contains(outer, pair) then
                nested = true
                break
            end
        end

        if nested then
            removed = removed + 1
        else
            table.insert(bucket, pair)
            table.insert(result, pair)
        end
    end

    table.sort(result, pair_less)

    return result, removed
end

function M.build(input, options)
    options = options or {}

    local unique = M.deduplicate(input)
    local filtered = unique
    local removed = 0

    if options.remove_nested ~= false then
        filtered, removed = M.remove_nested(unique)
    end

    local groups = M.group(filtered)

    return {
        groups = groups,
        pairs = filtered,

        input_pairs = #input,
        unique_pairs = #unique,

        removed_duplicates = #input - #unique,
        removed_nested = removed,

        group_count = #groups,
        pair_count = #filtered,
    }
end

return M
