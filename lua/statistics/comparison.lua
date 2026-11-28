local M = {}

local function metrics(before, after)
    local result = {}

    for key, value in pairs(after or {}) do
        if type(value) == "number" then
            local old = (before or {})[key] or 0

            if type(old) == "number" then
                result[key] = {
                    before = old,
                    after = value,
                    delta = value - old,
                }
            end
        end
    end

    for key, value in pairs(before or {}) do
        if type(value) == "number"
            and not result[key] then

            result[key] = {
                before = value,
                after = 0,
                delta = -value,
            }
        end
    end

    return result
end

local function compare_entries(before, after, key_fn)
    local entries = {}

    for _, entry in ipairs(before or {}) do
        local key = key_fn(entry)

        entries[key] = {
            name = key,
            before = entry,
        }
    end

    for _, entry in ipairs(after or {}) do
        local key = key_fn(entry)

        entries[key] = entries[key] or {
            name = key,
        }

        entries[key].after = entry
    end

    local result = {}

    for _, entry in pairs(entries) do
        entry.metrics = metrics(
            entry.before,
            entry.after
        )

        if not entry.before then
            entry.status = "added"
        elseif not entry.after then
            entry.status = "removed"
        else
            entry.status = "unchanged"

            for _, metric in pairs(entry.metrics) do
                if metric.delta ~= 0 then
                    entry.status = "changed"
                    break
                end
            end
        end

        table.insert(result, entry)
    end

    table.sort(result, function(a, b)
        return a.name < b.name
    end)

    return result
end

function M.build(before, after)
    return {
        before = before,
        after = after,

        totals = metrics(
            before.totals,
            after.totals
        ),

        files = compare_entries(
            before.files,
            after.files,
            function(file)
                return file.path
            end
        ),

        packages = compare_entries(
            before.packages,
            after.packages,
            function(package)
                return package.path .. ":" .. package.name
            end
        ),

        languages = compare_entries(
            before.languages,
            after.languages,
            function(language)
                return language.name
            end
        ),
    }
end

return M
