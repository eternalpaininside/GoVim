local M = {}

local metrics = {
	["sec/op"] = "EXECUTION TIME",
	["B/op"] = "MEMORY USAGE",
	["allocs/op"] = "ALLOCATIONS",
}

local function split_csv(line)
	local fields = {}
	local field = {}
	local quoted = false
	local i = 1

	while i <= #line do
		local char = line:sub(i, i)

		if char == '"' then
			if quoted and line:sub(i + 1, i + 1) == '"' then
				field[#field + 1] = '"'
				i = i + 1
			else
				quoted = not quoted
			end
		elseif char == "," and not quoted then
			fields[#fields + 1] = table.concat(field)
			field = {}
		else
			field[#field + 1] = char
		end

		i = i + 1
	end

	fields[#fields + 1] = table.concat(field)

	return fields
end

local function format_value(value, metric)
	if value == nil then
		return "-"
	end

	if metric == "sec/op" then
		if value >= 1 then
			return string.format("%.3f s", value)
		elseif value >= 1e-3 then
			return string.format("%.3f ms", value * 1e3)
		elseif value >= 1e-6 then
			return string.format("%.3f µs", value * 1e6)
		end

		return string.format("%.3f ns", value * 1e9)
	end

	if metric == "B/op" then
		if value >= 1024 then
			return string.format("%.3f KiB", value / 1024)
		end

		return string.format("%.4g B", value)
	end

	return string.format("%.6g", value)
end

local function parse_row(fields, metric)
	local name = fields[1]
	local before = tonumber(fields[2])
	local after = tonumber(fields[4])

	if before == nil and after == nil then
		return nil
	end

	local delta = fields[6]
	local status

	if before == nil then
		status = "Target only"
		delta = "-"
	elseif after == nil then
		status = "Baseline only"
		delta = "-"
	elseif delta == "~" then
		status = "Not significant"
	elseif delta == nil or delta == "" or delta == "?" then
		status = "Unavailable"
		delta = "-"
	else
		status = "Compared"
	end

	return {
		name = name == "geomean" and "Geomean" or name,

		before = format_value(before, metric),
		after = format_value(after, metric),

		before_value = before,
		after_value = after,

		before_ci = fields[3],
		after_ci = fields[5],

		delta = delta,
		p_value = fields[7],
		status = status,
	}
end

function M.parse(output)
	local metadata = {}
	local sections = {}
	local current

	for _, raw in ipairs(vim.split(output, "\n", {
		plain = true,
	})) do
		local line = vim.trim(raw)
		local key, value = line:match("^([%w_]+):%s*(.+)$")

		if line == "" then
			current = nil
		elseif key and value then
			metadata[key] = value
			current = nil
		else
			local fields = split_csv(line)
			local metric = fields[2]

			if fields[1] == "" and metrics[metric] then
				current = {
					metric = metric,
					title = metrics[metric],
					rows = {},
					metadata = vim.deepcopy(metadata),
				}

				sections[#sections + 1] = current
			elseif current and fields[1] ~= "" then
				local row = parse_row(
					fields,
					current.metric
				)

				if row then
					current.rows[#current.rows + 1] = row
				end
			end
		end
	end

	return metadata, sections
end

return M
