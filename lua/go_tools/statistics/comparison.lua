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

function M.change_percent(before, after)
    if type(before) ~= "number" or type(after) ~= "number" or before == 0 then return nil end
    return (after - before) / math.abs(before) * 100
end

local function report_valid_metric(metric)
	return type(metric) == "table"
		and type(metric.before) == "number"
		and type(metric.after) == "number"
end


local function report_delta(metric)
	return metric.after - metric.before
end


local function report_sort_value(entry, state)
	if state.sort == "name" then
		return entry.name or ""
	end

	local metric = entry.metrics[state.metric]

	if not report_valid_metric(metric) then
		return nil
	end

	if state.sort == "absolute" then
		return math.abs(report_delta(metric))
	elseif state.sort == "percent" then
		return M.change_percent(
			metric.before,
			metric.after
		)
	elseif state.sort == "delta" then
		return report_delta(metric)
	end

	return metric[state.sort]
end


local function report_get_entries(state)
	local entries = state.data[
	state.category
	] or {}

	local result = {}

	for _, entry in ipairs(entries) do
		local metric = entry.metrics
			and entry.metrics[state.metric]

		if report_valid_metric(metric) then
			local changed = report_delta(metric) ~= 0
				or entry.status == "added"
				or entry.status == "removed"

			if not state.changed_only or changed then
				table.insert(result, entry)
			end
		end
	end

	table.sort(result, function(a, b)
		local av = report_sort_value(a, state)
		local bv = report_sort_value(b, state)

		if av == nil and bv == nil then
			return a.name < b.name
		elseif av == nil then
			return false
		elseif bv == nil then
			return true
		end

		if av == bv then
			return a.name < b.name
		end

		if state.descending then
			return av > bv
		end

		return av < bv
	end)

	return result
end



M.valid_metric, M.delta, M.select_entries = report_valid_metric, report_delta, report_get_entries

return M
