local M = {}

local BASE = 257
local MOD = 1000000007

M.BASE = BASE
M.MOD = MOD

local function validate_window(window)
    assert(
        type(window) == "number"
            and window >= 1
            and window % 1 == 0,
        "Window must be a positive integer"
    )
end

function M.hash_string(value)
    assert(
        type(value) == "string",
        "Expected string"
    )

    local hash = 0

    for index = 1, #value do
        hash = (
            hash * BASE
            + value:byte(index)
        ) % MOD
    end

    return hash
end

function M.encode(keys)
    local result = {}
    local cache = {}

    for index, key in ipairs(keys) do
        local hash = cache[key]

        if hash == nil then
            hash = M.hash_string(key)
            cache[key] = hash
        end

        result[index] = hash
    end

    return result
end

function M.power(exponent)
    assert(
        type(exponent) == "number"
            and exponent >= 0
            and exponent % 1 == 0,
        "Invalid exponent"
    )

    local result = 1

    for _ = 1, exponent do
        result = (result * BASE) % MOD
    end

    return result
end

function M.hash(values, first, last)
    first = first or 1
    last = last or #values

    assert(
        first >= 1
            and last <= #values
            and first <= last + 1,
        "Invalid hash range"
    )

    local hash = 0

    for index = first, last do
        hash = (
            hash * BASE
            + values[index]
        ) % MOD
    end

    return hash
end

local function multiply_mod(a, b)
    local result = 0

    while b > 0 do
        if b % 2 == 1 then
            result = (result + a) % MOD
        end

        a = (a + a) % MOD
        b = math.floor(b / 2)
    end

    return result
end

function M.roll(hash, outgoing, incoming, power)
    local removed = multiply_mod(
        outgoing,
        power
    )

    hash = (hash - removed) % MOD

    return (
        hash * BASE + incoming
    ) % MOD
end

function M.windows(values, window)
    validate_window(window)

    local result = {}

    if #values < window then
        return result
    end

    local power = M.power(window - 1)

    local hash = M.hash(
        values,
        1,
        window
    )

    table.insert(result, {
        hash = hash,
        first = 1,
        last = window,
    })

    for first = 2, #values - window + 1 do
        local last = first + window - 1

        hash = M.roll(
            hash,
            values[first - 1],
            values[last],
            power
        )

        table.insert(result, {
            hash = hash,
            first = first,
            last = last,
        })
    end

    return result
end

function M.build(keys, window)
    return M.windows(
        M.encode(keys),
        window
    )
end

function M.equal_ranges(
    left,
    left_first,
    right,
    right_first,
    length
)
    if length < 0
        or left_first < 1
        or right_first < 1
        or left_first + length - 1 > #left
        or right_first + length - 1 > #right then

        return false
    end

    for offset = 0, length - 1 do
        if left[left_first + offset]
            ~= right[right_first + offset] then

            return false
        end
    end

    return true
end

function M.index(fingerprints)
    local result = {}

    for _, fingerprint in ipairs(fingerprints) do
        local hash = fingerprint.hash

        if not result[hash] then
            result[hash] = {}
        end

        table.insert(
            result[hash],
            fingerprint
        )
    end

    return result
end

return M
