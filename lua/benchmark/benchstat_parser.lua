local M = {}
local metrics = {
	["sec/op"] = "EXECUTION TIME",
	["B/op"] = "MEMORY USAGE",
	["allocs/op"] = "ALLOCATIONS",
}

local function clean_value(value, metric)
	if not value then
		return "—"
	end

	if metric == "sec/op" then
		local units = {
			n = " ns",
			["µ"] = " µs",
			m = " ms",
		}

		for suffix, unit in pairs(units) do
			if value:sub(- #suffix) == suffix then
				return value:sub(1, - #suffix - 1) .. unit
			end
		end

		if tonumber(value) then
			return value .. " s"
		end
	elseif metric == "B/op" then
		if tonumber(value) == 0
			or value:match("^0%.?0*Ki$")
		then
			return "0 B"
		end

		local number, suffix =
			value:match("^([%d%.]+)([KMGT]i)$")

		if number then
			return number .. " " .. suffix .. "B"
		end

		if tonumber(value) then
			return value .. " B"
		end
	elseif metric == "allocs/op" then
		local number = tonumber(value)

		if number and number % 1 == 0 then
			return tostring(math.floor(number))
		end
	end

	return value
end

local function parse(output)
	local sections = {}
	local metadata = {}
	local current = nil

	for _, raw in ipairs(vim.split(output, "\n", {
		plain = true,
	})) do
		local line = vim.trim(raw)

		local key, value =
			line:match("^([%w_]+):%s*(.+)$")

		if key and value then
			metadata[key] = value
		end

		local metric = nil

		if line:find("vs base", 1, true) then
			for name in pairs(metrics) do
				if line:find(name, 1, true) then
					metric = name
					break
				end
			end
		end

		if metric then
			current = {
				metric = metric,
				title = metrics[metric],
				rows = {},
			}

			table.insert(sections, current)
		elseif current and line ~= ""
			and not line:find("|", 1, true)
		then
			-- Regular benchmark row:
			-- Append  2.919µ ± 1%  1.696µ ± 7%  -41.89%

			local name, before, after, tail =
				line:match(
					"^(%S+)%s+(%S+)%s+±%s+%S+"
					.. "%s+(%S+)%s+±%s+%S+%s*(.*)$"
				)

			-- Geometric mean has no confidence interval.
			if not name then
				name, before, after, tail =
					line:match(
						"^(geomean)%s+(%S+)%s+(%S+)%s*(.*)$"
					)
			end

			if name and before and after then
				local delta =
					tail:match("^([+-]%d+%.?%d*%%)")

				if not delta then
					if tail:match("^~") then
						delta = "~"
					elseif tail:match("^%?") then
						delta = "?"
					end
				end

				if delta then
					-- Hide undefined geometric means.
					if not (name == "geomean" and delta == "?") then
						table.insert(current.rows, {
							name = name == "geomean"
								and "Geomean" or name,

							before = clean_value(
								before, current.metric
							),

							after = clean_value(
								after, current.metric
							),

							delta = delta,
						})
					end
				end
			end
		end
	end

	return metadata, sections
end

M.parse = parse
return M
