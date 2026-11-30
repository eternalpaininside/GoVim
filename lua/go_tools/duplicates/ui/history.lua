local M = {}
local list = require("core.ui.list")
local actions = require("core.ui.actions")

local ui = require("go_tools.duplicates.ui")
local history = require("go_tools.duplicates.storage.history")
local config = require("go_tools.duplicates.config")
local export = require("go_tools.duplicates.storage.export")

M.sorts = {
	"date",
	"name",
	"density",
	"groups",
	"lines",
	"tokens",
}

M.sort_labels = {
	date = "Date",
	name = "Name",
	density = "Duplication density",
	groups = "Duplicate groups",
	lines = "Duplicated lines",
	tokens = "Duplicated tokens",
}

local sort_fields = {
	date = "timestamp",
	name = "name",
	density = "density",
	groups = "group_count",
	lines = "duplicated_lines",
	tokens = "duplicated_tokens",
}

function M.new_state()
	return {
		entries = {},
		snapshots = {},
		expanded = {},

		search = "",
		sort = "date",
		descending = true,

		root = nil,
	}
end

function M.snapshot_id(entry)
	return "history:" .. entry.id
end

function M.reload(state, root)
	state.root = root
	state.entries = history.list(root)
	state.snapshots = {}

	local existing = {}

	for _, entry in ipairs(state.entries) do
		existing[entry.id] = true
	end

	for id in pairs(state.expanded) do
		if not existing[id] then
			state.expanded[id] = nil
		end
	end
end

function M.load(state, entry)
	if state.snapshots[entry.id] then
		return state.snapshots[entry.id]
	end

	local snapshot, err = history.load(
		state.root,
		entry.id
	)

	if not snapshot then
		return nil, err
	end

	state.snapshots[entry.id] = snapshot

	return snapshot
end

function M.select(entries, state)
    local search = state.search:lower()
    return list.select(entries, state, {
        matches = function(entry)
            local git = entry.git or {}
            local text = table.concat({ entry.name or "", entry.id or "", git.branch or "", git.commit or "",
                os.date("%d.%m.%Y %H:%M:%S", entry.timestamp) }, " "):lower()
            return search == "" or text:find(search, 1, true) ~= nil
        end,
        value = function(entry, sort)
            local field = sort_fields[sort] or "timestamp"
            if field == "name" then return (entry[field] or ""):lower() end
            return entry[field] or 0
        end,
        tie = function(a, b) return a.id > b.id end,
    })
end
local expansion = list.expansion(function(entry) return entry.id end)
M.toggle, M.expand_all, M.collapse_all = expansion.toggle, expansion.expand_all, expansion.collapse_all

local function signed_density(value)
	return string.format("%+.2f pp", value)
end

local function overview(entries)
    if not entries[1] then return { { type = "heading", text = "History overview" }, { type = "empty", text = "No saved snapshots" } } end
    local latest, oldest = entries[1], entries[#entries]
    local change = latest.density - oldest.density
    local metrics = { { "Latest snapshot", latest.name }, { "First snapshot", oldest.name } }
    if entries[2] then
        local delta = latest.density - entries[2].density
        metrics[#metrics + 1] = { "Change since previous", signed_density(delta), ui.density_change_color(delta) }
    end
    return {
        { type = "heading", text = "History overview" },
        { type = "big_cards", items = {
            { "Snapshots", #entries, "blue" }, { "Latest density (%)", latest.density, ui.density_color(latest.density) },
            { "Density change (pp)", change, ui.density_change_color(change) },
        } }, { type = "metrics", items = metrics },
    }
end
local function trend(entries)
    if #entries < 2 then return { { type = "heading", text = "Duplication trend" }, { type = "empty", text = "At least two snapshots are required" } } end
    local points = {}
    for index = #entries, 1, -1 do points[#points + 1] = { value = entries[index].density, label = os.date("%d.%m", entries[index].timestamp) } end
    return {
        { type = "heading", text = "Duplication trend" }, { type = "chart", data = points, height = 8 },
        { type = "space" }, { type = "metrics", items = { { "Line duplication density", #points .. " snapshots", "muted" } } },
    }
end
local function snapshot_details(state, entry)
    local snapshot, err = M.load(state, entry)
    if not snapshot then return { { type = "empty", text = tostring(err or "Cannot load snapshot") } } end
    local data, git = snapshot.data, snapshot.git or {}
    local metrics = {}
    for _, item in ipairs({ { "Analyzed files", "total_files" }, { "Affected files", "affected_files" }, { "Skipped files", "skipped_files" },
        { "Total lines", "total_lines" }, { "Duplicated lines", "duplicated_lines" }, { "Total tokens", "total_tokens" },
        { "Duplicated tokens", "duplicated_tokens" }, { "Duplicate groups", "group_count" }, { "Occurrences", "occurrence_count" }, { "Pairs", "pair_count" } }) do
        metrics[#metrics + 1] = { "    " .. item[1], ui.number(data[item[2]]) }
    end
    metrics[#metrics + 1] = { "    Average similarity", ui.similarity(data.average_similarity), ui.similarity_color(data.average_similarity) }
    local density = {}
    for _, item in ipairs({ { "    Line density", data.density }, { "    Token density", data.token_density } }) do
        density[#density + 1] = { type = "metrics", items = { { item[1], ui.percent(item[2]), ui.density_color(item[2]) } } }
        density[#density + 1] = { type = "progress", value = item[2], width = 100000, margin = 4, padding_color = false, color = ui.density_color(item[2]) }
    end
    return {
        { type = "space" }, { type = "metrics", items = {
            { "    Saved at", os.date("%d.%m.%Y %H:%M:%S", snapshot.timestamp) }, { "    Branch", git.branch or "N/A", "purple" },
            { "    Commit", git.commit and git.commit:sub(1, 12) or "N/A", "cyan" },
        } }, { type = "space" }, { type = "metrics", items = metrics }, { type = "space" },
        { type = "group", items = density },
        { type = "custom", render = function(document) ui.distribution(document, data.kinds) end },
        { type = "space" }, { type = "separator" },
    }
end
local function snapshots(state)
    local entries = M.select(state.entries, state)
    return {
        { type = "heading", text = "Saved snapshots" },
        { type = "metrics", items = {
            { "Showing", string.format("%d / %d", #entries, #state.entries) },
            { "Sort", (M.sort_labels[state.sort] or state.sort) .. (state.descending and " ↓" or " ↑") },
        } },
        { type = "metrics", visible = state.search ~= "", items = { { "Search", state.search, "cyan" } } },
        { type = "space" }, { type = "empty", text = "No matching snapshots", visible = #entries == 0 },
        { type = "table", id = "duplicate-snapshots", controls = false, qualified_ids = false,
        rows = entries, row_id = M.snapshot_id,
        is_expanded = function(entry) return state.expanded[entry.id] end,
        columns = {
            { key = "name", label = "Snapshot", flex = 1, value = function(entry)
                return (state.expanded[entry.id] and "▾ " or "▸ ") .. entry.name
            end },
            { key = "timestamp", label = "Date", width = 16, format = function(value) return os.date("%d.%m.%y %H:%M", value) end },
            { key = "group_count", label = "Groups", width = 8, align = "right", format = "number" },
            { key = "duplicated_lines", label = "Lines", width = 10, align = "right", format = "number" },
            { key = "density", label = "Density", width = 10, align = "right", format = ui.percent, color = ui.density_color },
        },
        row_actions = function(entry) return { kind = "snapshot", entry = entry } end,
        details = function(entry) return snapshot_details(state, entry) end,

            visible = #entries > 0,
        },
    }
end
function M.components(result, state)
    state = state or M.new_state()
    if state.root ~= result.root then M.reload(state, result.root) end
    return { { type = "group", items = overview(state.entries) }, { type = "group", items = trend(state.entries) }, { type = "group", items = snapshots(state) } }
end
function M.render(document, result, state)
    require("core.ui").compose(document, M.components(result, state), state)
end

local function notify_error(err)
	vim.notify(
		tostring(err),
		vim.log.levels.ERROR
	)
end

function M.save(state, result, complete)
	require("core.ui").input({ options = {
		prompt = "Snapshot name: ",
		default = os.date("%Y-%m-%d %H:%M:%S"),
	}, on_submit = function(name)
		if name == nil then
			return
		end

		name = vim.trim(name)

		if name == "" then
			notify_error("Snapshot name is empty")
			return
		end

		local snapshot, err = history.save(
			result.root,
			result,
			{
				name = name,
				settings = result.settings
					or config.get(),
				git = result.git,
			}
		)

		if not snapshot then
			notify_error(err)
			return
		end

		M.reload(state, result.root)

		vim.notify(
			"Snapshot saved: " .. snapshot.name,
			vim.log.levels.INFO
		)

		complete(M.snapshot_id(snapshot))
	end })
end

function M.rename(state, entry, complete)
    actions.rename({
        prompt = "Rename snapshot: ", default = entry.name,
        apply = function(name) return history.rename(state.root, entry.id, name) end,
        error = notify_error,
        complete = function()
            M.reload(state, state.root)
            complete(M.snapshot_id(entry))
        end,
    })
end
function M.delete(state, entry, complete)
    actions.remove({
        prompt = "Delete " .. entry.name .. "?",
        apply = function() return history.delete(state.root, entry.id) end,
        error = notify_error,
        complete = function()
            M.reload(state, state.root)
            vim.notify("Snapshot deleted", vim.log.levels.INFO)
            complete()
        end,
    })
end
local function snapshot_result(snapshot)
	return {
		root = snapshot.root,
		timestamp = snapshot.timestamp,
		git = snapshot.git,

		statistics = snapshot.data,
		groups = snapshot.data.groups or {},
	}
end

function M.export(state, entry)
	local snapshot, err = M.load(state, entry)

	if not snapshot then
		notify_error(err)
		return
	end

	local result = snapshot_result(snapshot)

	local function write(format, category)
		local extension = format == "markdown"
			and "md"
			or format

		local filename = "duplicates-"
			.. snapshot.id
			.. (category and "-" .. category or "")
			.. "." .. extension

		require("core.ui").input({ options = {
			prompt = "Export path: ",
			default = vim.fs.joinpath(
				state.root,
				filename
			),
			completion = "file",
		}, on_submit = function(path)
			if not path or vim.trim(path) == "" then
				return
			end

			path = vim.fn.fnamemodify(
				vim.fn.expand(path),
				":p"
			)

			local function perform(overwrite)
				local ok, write_error = export.write(
					result,
					path,
					format,
					{
						category = category,
						overwrite = overwrite,
					}
				)

				if not ok then
					notify_error(write_error)
					return
				end

				vim.notify(
					"Exported: " .. path,
					vim.log.levels.INFO
				)
			end

			if vim.fn.filereadable(path) == 1 then
				require("core.ui").select({ items = {
					"Cancel",
					"Overwrite",
				}, options = {
					prompt = "File already exists",
				}, on_select = function(choice)
					if choice == "Overwrite" then
						perform(true)
					end
				end })
			else
				perform(false)
			end
		end })
	end

	require("core.ui").select({ items = {
		"json",
		"csv",
		"markdown",
	}, options = {
		prompt = "Export format",
	}, on_select = function(format)
		if not format then
			return
		end

		if format == "csv" then
			require("core.ui").select({ items = {
				"files",
				"packages",
				"groups",
				"occurrences",
			}, options = {
				prompt = "CSV category",
			}, on_select = function(category)
				if category then
					write(format, category)
				end
			end })
		else
			write(format)
		end
	end })
end

local comparison_metrics = {
	{ "Analyzed files",    "total_files" },
	{ "Affected files",    "affected_files" },
	{ "Skipped files",     "skipped_files" },

	{ "Total lines",       "total_lines" },
	{ "Duplicated lines",  "duplicated_lines" },

	{ "Total tokens",      "total_tokens" },
	{ "Duplicated tokens", "duplicated_tokens" },

	{ "Duplicate groups",  "group_count" },
	{ "Occurrences",       "occurrence_count" },
	{ "Pairs",             "pair_count" },

	{ "Line density",      "density",          true },
	{ "Token density",     "token_density",    true },
}

local function comparison_components(left, right)
    local change = right.data.density - left.data.density
    local rows, kinds = {}, {}
    for _, metric in ipairs(comparison_metrics) do
        local a, b = left.data[metric[2]] or 0, right.data[metric[2]] or 0
        local format = metric[3] and ui.percent or ui.number
        local meaningful = metric[2]:find("^duplicated_") or metric[3] or vim.tbl_contains({ "group_count", "occurrence_count", "pair_count", "affected_files" }, metric[2])
        rows[#rows + 1] = { name = metric[1], before = format(a), after = format(b), delta = metric[3] and signed_density(b - a) or ui.delta(b - a),
            color = meaningful and ui.density_change_color(b - a) or "text" }
    end
    for _, kind in ipairs({ "exact", "structural", "similar" }) do
        local a, b = left.data.kinds[kind] or 0, right.data.kinds[kind] or 0
        kinds[#kinds + 1] = { name = ui.kind_label(kind), before = ui.number(a), after = ui.number(b), delta = ui.delta(b - a), color = ui.density_change_color(b - a) }
    end
    local columns = {
        { key = "name", label = "Metric", flex = 1 },
        { key = "before", label = "Baseline", width = 13, align = "right" },
        { key = "after", label = "Target", width = 13, align = "right" },
        { key = "delta", label = "Change", width = 14, align = "right", color = function(_, row) return row.color end },
    }
    return {
        { type = "heading", text = "Snapshot comparison" }, { type = "metrics", items = { { "Baseline", left.name, "blue" }, { "Target", right.name, "cyan" } } },
        { type = "group", visible = not vim.deep_equal(left.settings, right.settings), items = {
            { type = "space" }, { type = "text", text = "  Warning: analysis settings differ", color = "yellow" },
        } },
        { type = "heading", text = "Density change" }, { type = "big_cards", items = {
            { "Baseline (%)", left.data.density, ui.density_color(left.data.density) },
            { "Target (%)", right.data.density, ui.density_color(right.data.density) },
            { "Change (pp)", change, ui.density_change_color(change) },
        } },
        { type = "table", id = "metrics", title = "Metrics", controls = false, spacing = false, separator = false, rows = rows, row_id = "name", columns = columns },
        { type = "table", id = "kinds", title = "Duplicate types", controls = false, spacing = false, separator = false, rows = kinds, row_id = "name", columns = columns },
    }
end
function M.open_comparison(left, right)
    local state = { left = left, right = right }
    return require("core.ui").report({
        title = " Snapshot Comparison ", filetype = "go_duplicates_comparison", state = state,
        components = function() return comparison_components(state.left, state.right) end,
        footer = "s Swap · q Close",
        commands = { s = { run = function() state.left, state.right = state.right, state.left end, refresh = true } },
    })
end

function M.compare(state, entry)
	local candidates = {}

	for _, other in ipairs(state.entries) do
		if other.id ~= entry.id then
			table.insert(candidates, other)
		end
	end

	if #candidates == 0 then
		vim.notify(
			"At least two snapshots are required",
			vim.log.levels.WARN
		)

		return
	end

	require("core.ui").select({ items = candidates, options = {
		prompt = "Select target snapshot",

		format_item = function(item)
			return string.format(
				"%s | %s | %s",
				item.name,
				os.date(
					"%d.%m.%Y %H:%M",
					item.timestamp
				),
				ui.percent(item.density)
			)
		end,
	}, on_select = function(choice)
		if not choice then
			return
		end

		local left, left_error = M.load(
			state,
			entry
		)

		local right, right_error = M.load(
			state,
			choice
		)

		if not left or not right then
			notify_error(
				left_error or right_error
			)

			return
		end

		M.open_comparison(left, right)
	end })
end

return M
