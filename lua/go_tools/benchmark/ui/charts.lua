local M = {}

function M.performance(rows)
    local groups = {}
    local order = {}

    for _, row in ipairs(rows) do
        local metric = row.metrics["ns/op"]

        if metric then
            local group = groups[row.benchmark]

            if not group then
                group = {}

                groups[row.benchmark] = group
                order[#order + 1] = row.benchmark
            end

            group[#group + 1] = {
                label = "CPU " .. row.cpu,
                value = metric.avg,
            }
        end
    end

    local components = {}

    for _, name in ipairs(order) do
        local points = groups[name]

        if #points > 1 then
            components[#components + 1] = {
                type = "heading",
                text = name,
            }

            components[#components + 1] = {
                type = "chart",
                points = points,
                height = 8,
                color = "cyan",
                summary = false,

                format = function(value)
                    return string.format("%.2f", value)
                end,
            }

            components[#components + 1] = {
                type = "space",
            }
        end
    end

    return components
end

return M
