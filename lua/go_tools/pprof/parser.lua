local M = {}

local function percentage(value)
	return tonumber((value:gsub("%%", ""))) or 0
end

function M.parse(output)
	local metadata = {}
	local rows = {}

	output = output or ""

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
			rows[#rows + 1] = {
				id = name .. ":" .. (#rows + 1),
				name = name,

				flat = flat,
				cumulative = cumulative,

				flat_percent = percentage(flat_percent),
				sum_percent = percentage(sum_percent),
				cumulative_percent = percentage(
					cumulative_percent
				),

				runtime = name:match("^runtime%.") ~= nil
					or name:match("^runtime/") ~= nil,
			}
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

return M
