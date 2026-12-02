local M = {}

local function delta_color(value)
	local number = tonumber(
		(tostring(value):gsub("%%", ""))
	)

	if not number or number == 0 then
		return "muted"
	elseif number < 0 then
		return "green"
	end

	return "red"
end

local function comparison_table(section, index)
	return {
		type = "table",
		id = "comparison_" .. index,

		rows = section.rows,
		row_separators = true,

		columns = {
			{
				key = "name",
				label = "BENCHMARK",
				flex = 1,
			},
			{
				key = "before",
				label = "BEFORE",
				width = 16,
				align = "center",
			},
			{
				key = "after",
				label = "AFTER",
				width = 16,
				align = "center",
			},
			{
				key = "delta",
				label = "DELTA",
				width = 14,
				align = "center",
				color = delta_color,
			},
			{
				key = "status",
				label = "STATUS",
				width = 20,
				align = "center",
				color = function(value)
					if value == "Compared" then
						return "green"
					elseif value == "Baseline only" then
						return "yellow"
					elseif value == "Target only" then
						return "cyan"
					end

					return "muted"
				end,
			},
		},
	}
end

function M.components(state)
	local comparison = state.comparison

	local components = {
		{ type = "space" },
		{
			type = "heading",
			text = "COMPARISON",
		},
		{
			type = "text",
			text = "  Baseline: " .. (
				comparison.baseline
				and comparison.baseline.name
				or "Not selected"
			),
		},
		{
			type = "text",
			text = "  Target:   " .. (
				comparison.candidate
				and comparison.candidate.name
				or "Not selected"
			),
		},
		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },
	}

	if comparison.loading then
		components[#components + 1] = {
			type = "text",
			text = "  Comparing results...",
			color = "yellow",
		}

		return components
	end

	if comparison.error then
		components[#components + 1] = {
			type = "text",
			text = "  " .. comparison.error,
			color = "red",
		}

		return components
	end

	if not comparison.output then
		components[#components + 1] = {
			type = "text",
			text = "  Select baseline and target",
			color = "muted",
		}

		return components
	end

	if comparison.mode == "raw" then
		for _, line in ipairs(vim.split(
			comparison.output,
			"\n",
			{ plain = true }
		)) do
			components[#components + 1] = {
				type = "text",
				text = "  " .. line,
			}
		end

		return components
	end

	local count = 0

	for index, section in ipairs(
		comparison.sections or {}
	) do
		if #section.rows > 0 then
			if count > 0 then
				vim.list_extend(components, {
					{ type = "space" },
					{ type = "separator" },
					{ type = "space" },
				})
			end

			components[#components + 1] = {
				type = "heading",
				text = section.title
					.. " (" .. section.metric .. ")",
			}

			components[#components + 1] =
				comparison_table(section, index)

			count = count + #section.rows
		end
	end

	if count == 0 then
		components[#components + 1] = {
			type = "text",
			text = "  No parsed results. Press m for raw output.",
			color = "yellow",
		}
	end

	return components
end

function M.tab(state, callbacks)
	return {
		id = "comparison",
		label = "Comparison",
		navigation = "free",

		components = function()
			return M.components(state)
		end,

		actions = {
			b = {
				handler = callbacks.baseline,
			},
			t = {
				handler = callbacks.candidate,
			},
			m = {
				handler = function()
					local comparison = state.comparison

					comparison.mode =
						comparison.mode == "raw"
						and "formatted"
						or "raw"

					return true
				end,
			},
		},

		footer = function()
			return "b Baseline | t Target | m Mode"
				.. " | C Settings | q Close"
		end,
	}
end

return M
