local M = {}

local function add_metric(group, name, value)
	local metric = group.metrics[name]

	if not metric then
		metric = {
			count = 0,
			sum = 0,
			min = value,
			max = value,
			avg = 0,
			m2 = 0,
		}

		group.metrics[name] = metric
	end

	metric.count = metric.count + 1
	metric.sum = metric.sum + value

	metric.min = math.min(metric.min, value)
	metric.max = math.max(metric.max, value)

	local delta = value - metric.avg

	metric.avg = metric.avg
		+ delta / metric.count

	metric.m2 = metric.m2
		+ delta * (value - metric.avg)

	if metric.count > 1 then
		metric.stddev = math.sqrt(
			math.max(0, metric.m2)
			/ (metric.count - 1)
		)

		metric.cv = metric.avg ~= 0
			and metric.stddev / math.abs(metric.avg) * 100
			or nil
	end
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

function M.scaling(rows)
	local baselines = {}
	local result = {}

	for _, row in ipairs(rows) do
		local metric = row.metrics["ns/op"]

		if metric and metric.avg > 0 then
			local baseline = baselines[row.benchmark]

			if not baseline or row.cpu < baseline.cpu then
				baselines[row.benchmark] = {
					cpu = row.cpu,
					avg = metric.avg,
				}
			end
		end
	end

	for _, row in ipairs(rows) do
		local metric = row.metrics["ns/op"]
		local baseline = baselines[row.benchmark]

		if metric and baseline and metric.avg > 0 then
			result[#result + 1] = {
				id = row.id,
				benchmark = row.benchmark,
				cpu = row.cpu,
				runs = row.runs,

				avg = metric.avg,
				stddev = metric.stddev,
				cv = metric.cv,

				baseline = baseline.cpu,

				reduction = (
					1 - metric.avg / baseline.avg
				) * 100,

				speedup = baseline.avg / metric.avg,
			}
		end
	end

	return result
end

return M
