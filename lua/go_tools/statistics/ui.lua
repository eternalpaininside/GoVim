local base = require("core.ui.functional")

local M = setmetatable({}, {
	__index = base,
})

function M.language_distribution(document, entries)
	local palette = {
		Go = "#7dcfff",
		SQL = "#e0af68",
		YAML = "#bb9af7",
		Lua = "#7aa2f7",
		Python = "#e0af68",
		JavaScript = "#e0af68",
		TypeScript = "#7aa2f7",
		JSON = "#9ece6a",
		Markdown = "#a9b1d6",
		["Go Module"] = "#9ece6a",
		["Go Checksums"] = "#bb9af7",
		Other = "#565f89",
	}

	local fallback = {
		"#f7768e",
		"#73daca",
		"#ff9e64",
		"#9d7cd8",
		"#a9b1d6",
	}

	local items = {}
	local total = 0

	for _, entry in ipairs(entries) do
		total = total + (entry.lines or 0)
	end

	for index, entry in ipairs(entries) do
		local group = "language_" .. index

		vim.api.nvim_set_hl(
			0,
			"ProjectStats_" .. group,
			{
				fg = palette[entry.name]
					or fallback[
					(index - 1) % #fallback + 1
					],
			}
		)

		table.insert(items, {
			name = entry.name,
			value = entry.lines or 0,
			color = group,
		})
	end

	table.sort(items, function(a, b)
		if a.value == b.value then
			return a.name < b.name
		end

		return a.value > b.value
	end)

	M.add(document, "")
	M.stacked_bar(document, items)
	M.add(document, "")

	local name_width = math.max(
		8,
		document.width - 29
	)

	for _, item in ipairs(items) do
		local percentage = total > 0
			and item.value / total * 100
			or 0

		M.segments(document, {
			{ "  " },
			{ "● ", item.color },
			{ M.fit(item.name, name_width), "text" },
			{
				M.fit(
					M.number(item.value) .. " LOC",
					15,
					true
				),
				"muted",
			},
			{
				M.fit(
					string.format("%.2f%%", percentage),
					10,
					true
				),
				"text",
			},
		})
	end
end

return M
