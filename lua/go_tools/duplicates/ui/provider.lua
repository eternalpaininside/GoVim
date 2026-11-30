local M = {}

local function affected_entries(entries, limit)
    local result = {}

    for _, entry in ipairs(entries or {}) do
        if entry.duplicated_lines > 0 then
            result[#result + 1] = entry
        end
    end

    table.sort(result, function(a, b)
        if a.density ~= b.density then
            return a.density > b.density
        end

        if a.duplicated_lines ~= b.duplicated_lines then
            return a.duplicated_lines > b.duplicated_lines
        end

        return (a.path or a.name) < (b.path or b.name)
    end)

    while #result > limit do
        table.remove(result)
    end

    return result
end

function M.overview(result)
    return {
        load = function()
            local current = type(result) == "function"
                and result()
                or result

            if not current then
                return nil
            end

            local stats = current.statistics
            local cache = current.cache or {}

            local hit_rate

            if cache.cached ~= nil and cache.parsed ~= nil then
                local total = cache.cached + cache.parsed

                if total > 0 then
                    hit_rate = cache.cached / total * 100
                end
            end

            return {
                root = current.root,
                timestamp = current.timestamp,
                duration_ms = current.duration_ms,

                statistics = stats,
                cache = cache,
                hit_rate = hit_rate,

                largest_group = stats.largest_group,

                affected_files = affected_entries(
                    stats.files,
                    10
                ),

                affected_packages = affected_entries(
                    stats.packages,
                    10
                ),
            }
        end,
    }
end

return M
