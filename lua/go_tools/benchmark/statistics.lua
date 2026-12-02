local M = {}

local function add_metric(group, name, value)
    local metric = group.metrics[name]

    if not metric then
        metric = {
            count = 0,
            sum = 0,
            min = value,
            max = value,
        }

        group.metrics[name] = metric
    end

    metric.count = metric.count + 1
    metric.sum = metric.sum + value
    metric.min = math.min(metric.min, value)
    metric.max = math.max(metric.max, value)
    metric.avg = metric.sum / metric.count
end

function M.aggregate(results)
    local groups = {}
    local rows = {}

    for _, result in ipairs(results) do
        local id = result.benchmark
            .. ":" .. tostring(result.cpu)

        local group = groups[id]

        if not group then
            group = {
                id = id,
                benchmark = result.benchmark,
                cpu = result.cpu,
                runs = 0,
                iterations = 0,
                metrics = {},
            }

            groups[id] = group
            rows[#rows + 1] = group
        end

        group.runs = group.runs + 1

        group.iterations = group.iterations
            + result.iterations

        for name, value in pairs(result.metrics) do
            add_metric(group, name, value)
        end
    end

    table.sort(rows, function(a, b)
        if a.benchmark == b.benchmark then
            return a.cpu < b.cpu
        end

        return a.benchmark < b.benchmark
    end)

    return rows
end

return M
