local M = {}
local ui = require("go_tools.duplicates.ui")

local function affected_entries(entries, limit)
	local result = {}

	for _, entry in ipairs(entries or {}) do
		if entry.duplicated_lines > 0 then
			table.insert(result, entry)
		end
	end

	table.sort(result, function(a, b)
		if a.density ~= b.density then
			return a.density > b.density
		end

		if a.duplicated_lines ~= b.duplicated_lines then
			return a.duplicated_lines
				> b.duplicated_lines
		end

		return (a.path or a.name)
			< (b.path or b.name)
	end)

	while #result > limit do
		table.remove(result)
	end

	return result
end


local function affected_table(entries, kind, width)
    local rows = affected_entries(entries, 10)
    if #rows == 0 then return { type = "empty", text = "No affected " .. (kind == "file" and "files" or "packages") } end
    local file = kind == "file"
    local columns = ui.columns({ width = width }, {
        { name = file and "File" or "Package" },
        { name = file and "Lines" or "Files", width = file and 10 or 8, right = true },
        { name = "Duplicated", width = 12, right = true },
        { name = "Density", width = 10, right = true },
    })
    if not columns then return { type = "empty", text = "Window is too narrow" } end
    return {
        type = "table", id = "overview:" .. kind, qualified_ids = false,
        controls = false, spacing = false, separator = false, rows = rows,
        row_id = function(row) return "overview:" .. kind .. ":" .. (file and row.path or row.name) end,
        columns = {
            { key = "name", label = columns[1].name, width = columns[1].width,
                value = function(row) return file and (row.relative_path or row.path) or row.name end },
            { key = file and "total_lines" or "files", label = columns[2].name, width = columns[2].width, align = "right", format = "number" },
            { key = "duplicated_lines", label = "Duplicated", width = columns[3].width, align = "right", format = "number" },
            { key = "density", label = "Density", width = columns[4].width, align = "right", format = ui.percent, color = ui.density_color },
        },
        row_actions = function(row) return { kind = kind, [kind] = row } end,
    }
end

local function largest_group(group)
    if not group then return { { type = "empty", text = "No duplicate groups" } } end
    return {
        { type = "metrics", items = {
            { "Type", ui.kind_label(group.kind), ui.kind_color(group.kind) },
            { "Occurrences", ui.number(group.occurrence_count), "purple" }, { "Pairs", ui.number(group.pair_count) },
            { "Minimum similarity", ui.similarity(group.min_similarity), ui.similarity_color(group.min_similarity) },
            { "Maximum similarity", ui.similarity(group.max_similarity), ui.similarity_color(group.max_similarity) },
            { "Token range", ui.number(group.min_tokens) .. " - " .. ui.number(group.max_tokens) },
        } },
        { type = "space" },
        { type = "text", text = "  Open duplicate group", color = "blue",
            action = { kind = "group", group = group }, id = "overview:largest_group" },
    }
end

local function analysis(result)
    local stats, cache = result.statistics, result.cache or {}
    local items = { { type = "metrics", items = {
        { "Analyzed files", ui.number(stats.total_files) },
        { "Affected files", ui.number(stats.affected_files), "yellow" },
        { "Skipped invalid files", ui.number(stats.skipped_files), stats.skipped_files > 0 and "yellow" or "muted" },
    } } }
    if cache.cached ~= nil and cache.parsed ~= nil then
        local total = cache.cached + cache.parsed
        local rate = total > 0 and cache.cached / total * 100 or nil
        items[#items + 1] = { type = "space" }
        items[#items + 1] = { type = "metrics", items = {
            { "Cached files", ui.number(cache.cached), "green" }, { "Parsed files", ui.number(cache.parsed), "cyan" },
            { "Cache hit rate", ui.percent(rate), rate and "green" or "muted" },
        } }
    end
    if result.duration_ms ~= nil then
        items[#items + 1] = { type = "metrics", items = { { "Analysis time", string.format("%.2f ms", result.duration_ms), "cyan" } } }
    end
    return items
end

function M.components(result, width)
    local stats = result.statistics
    local density = {}
    for _, item in ipairs({ { "Line density", stats.density }, { "Token density", stats.token_density } }) do
        density[#density + 1] = { type = "metrics", items = { { item[1], ui.percent(item[2]), ui.density_color(item[2]) } } }
        density[#density + 1] = { type = "progress", value = item[2], width = math.max(1, width - 4), margin = 4, padding_color = false, color = ui.density_color(item[2]) }
        density[#density + 1] = { type = "space" }
    end
    return {
        { type = "heading", text = "Project overview" },
        { type = "big_cards", items = {
            { "Duplication (%)", stats.density, ui.density_color(stats.density) }, { "Groups", stats.group_count, "blue" },
            { "Occurrences", stats.occurrence_count, "purple" }, { "Duplicated lines", stats.duplicated_lines, "cyan" },
            { "Affected files", stats.affected_files, "yellow" }, { "Similarity (%)", stats.average_similarity * 100, ui.similarity_color(stats.average_similarity) },
        } },
        { type = "heading", text = "Duplication density" }, { type = "group", items = density },
        { type = "metrics", items = {
            { "Total lines", ui.number(stats.total_lines) }, { "Duplicated lines", ui.number(stats.duplicated_lines), "yellow" },
            { "Total tokens", ui.number(stats.total_tokens) }, { "Duplicated tokens", ui.number(stats.duplicated_tokens), "yellow" },
        } },
        { type = "heading", text = "Duplicate distribution" },
        { type = "custom", render = function(document) ui.distribution(document, stats.kinds) end },
        { type = "space" }, { type = "metrics", items = {
            { "Duplicate pairs", ui.number(stats.pair_count) }, { "Average similarity", ui.similarity(stats.average_similarity), ui.similarity_color(stats.average_similarity) },
        } },
        { type = "heading", text = "Largest duplicate group" }, { type = "group", items = largest_group(stats.largest_group) },
        { type = "heading", text = "Most affected files" }, affected_table(stats.files, "file", width),
        { type = "heading", text = "Most affected packages" }, affected_table(stats.packages, "package", width),
        { type = "heading", text = "Analysis information" }, { type = "group", items = analysis(result) },
    }
end

function M.render(document, result)
    require("core.ui").compose(document, M.components(result, document.width))
end

return M
