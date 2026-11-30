local M = {}
local function parse(output)
	local metadata = {}
	local rows = {}

	for _, raw in ipairs(vim.split(output, "\n", {
		plain = true,
	})) do
		local line = vim.trim(raw)

		local key, value = line:match(
			"^([%w_]+):%s*(.+)$"
		)

		if key and value then
			metadata[key:lower()] = value
		end

		local duration, samples, usage = line:match(
			"^Duration:%s*(.-),%s*Total samples%s*=%s*"
			.. "(.-)%s*%((.-)%)"
		)

		if duration then
			metadata.duration = duration
			metadata.samples = samples
			metadata.usage = usage
		end

		local coverage = line:match(
			"^Showing nodes accounting for .-,%s*"
			.. "([%d%.]+%%)"
		)

		if coverage then
			metadata.coverage = coverage
		end

		local flat, flat_percent, sum_percent,
		cumulative, cumulative_percent, name =
			line:match(
				"^(%S+)%s+"
				.. "([%d%.]+%%)%s+"
				.. "([%d%.]+%%)%s+"
				.. "(%S+)%s+"
				.. "([%d%.]+%%)%s+"
				.. "(.+)$"
			)

		if name then
			table.insert(rows, {
				name = name,
				flat = flat,
				flat_percent = flat_percent,
				sum_percent = sum_percent,
				cumulative = cumulative,
				cumulative_percent = cumulative_percent,
			})
		end
	end

	metadata.total = output:match(
		"Showing nodes accounting for .-,%s*"
		.. "[%d%.]+%% of (%S+) total"
	) or output:match(
		"Total samples%s*=%s*(%S+)"
	)

	return metadata, rows
end

M.parse = parse

-- Pure report projections shared by screen specifications.
local function report_prepare_rows(rows, state)
	local result = {}

	for _, item in ipairs(rows) do
		local is_runtime = item.name:match("^runtime%.")
			or item.name:match("^runtime/")

		if not state.hide_runtime or not is_runtime then
			table.insert(result, item)
		end
	end

	local field = state.sort == "self"
		and "flat_percent"
		or "cumulative_percent"

	table.sort(result, function(a, b)
		local av = tonumber(
			(a[field]:gsub("%%", ""))
		) or 0

		local bv = tonumber(
			(b[field]:gsub("%%", ""))
		) or 0

		if av == bv then
			return a.name < b.name
		end

		return av > bv
	end)

	return result
end


M.prepare_rows = report_prepare_rows

return M
