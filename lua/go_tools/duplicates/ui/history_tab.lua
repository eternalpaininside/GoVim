local M = {}

local history = require("go_tools.duplicates.storage.history")
local snapshot = require("go_tools.duplicates.ui.snapshot")
local config = require("go_tools.duplicates.config")
local export = require("go_tools.duplicates.ui.export")
local comparison = require("go_tools.duplicates.ui.snapshot_comparison")

local sorts = {
	{ label = "Newest",            value = "newest" },
	{ label = "Oldest",            value = "oldest" },
	{ label = "Name",              value = "name" },
	{ label = "Groups",            value = "groups" },
	{ label = "Duplicated lines",  value = "lines" },
	{ label = "Duplicated tokens", value = "tokens" },
}

local sort_fields = {
	density = "density",
	groups = "group_count",
	lines = "duplicated_lines",
	tokens = "duplicated_tokens",
}

local function compare(a, b, mode)
	local av
	local bv

	if mode == "name" then
		av = (a.name or ""):lower()
		bv = (b.name or ""):lower()
	else
		local field = sort_fields[mode] or "timestamp"

		av = a[field] or 0
		bv = b[field] or 0
	end

	if av == bv then
		return a.id > b.id
	end

	if mode == "oldest" or mode == "name" then
		return av < bv
	end

	return av > bv
end

local function percent(value)
	if value == nil then
		return "N/A"
	end

	return string.format("%.2f%%", value)
end

local function density_color(value)
	if value == nil then
		return "muted"
	elseif value >= 20 then
		return "red"
	elseif value >= 10 then
		return "yellow"
	end

	return "green"
end

local function delta_color(value)
	if not value or math.abs(value) < 0.000001 then
		return "muted"
	end

	return value < 0 and "green" or "red"
end

local function format_delta(value)
	if value == nil then
		return "N/A"
	end

	return string.format("%+.2f pp", value)
end

local function build_statistics(entries)
	local chronological = vim.list_extend({}, entries)

	table.sort(chronological, function(a, b)
		if a.timestamp == b.timestamp then
			return a.id < b.id
		end

		return a.timestamp < b.timestamp
	end)

	local stats = {
		points = {},
		deltas = {},

		latest = chronological[#chronological],
		oldest = chronological[1],

		best = nil,
		change = nil,
	}

	local previous

	for _, entry in ipairs(chronological) do
		if entry.density ~= nil then
			stats.points[#stats.points + 1] = {
				value = entry.density,

				label = os.date(
					"%d.%m %H:%M",
					entry.timestamp
				),
			}

			if not stats.best
				or entry.density < stats.best.density then
				stats.best = entry
			end

			if previous then
				stats.deltas[entry.id] =
					entry.density - previous.density
			end

			previous = entry
		end
	end

	if #stats.points > 1 then
		stats.change =
			stats.points[#stats.points].value
			- stats.points[1].value
	end

	return stats
end

local function matches(entry, query)
	query = tostring(query or ""):lower()

	if query == "" then
		return true
	end

	local git = entry.git or {}

	local text = table.concat({
		entry.name or "",
		entry.id or "",
		git.branch or "",
		git.commit or "",

		os.date(
			"%d.%m.%Y %H:%M:%S",
			entry.timestamp
		),
	}, " "):lower()

	return text:find(query, 1, true) ~= nil
end

local function components(context)
	local entries = context.data or {}
	local stats = build_statistics(entries)

	local result = {
		{
			type = "heading",
			text = "DUPLICATION HISTORY",
		},
		{
			type = "cards",
			columns = 4,
			large = true,

			items = {
				{
					label = "Snapshots",
					value = #entries,
					color = "cyan",
				},
				{
					label = "Latest density",

					value = percent(
						stats.latest and stats.latest.density
					),

					color = density_color(
						stats.latest and stats.latest.density
					),
				},
				{
					label = "Best density",

					value = percent(
						stats.best and stats.best.density
					),

					color = "green",
				},
				{
					label = "Density change",

					value = stats.change
						and string.format("%+.2f", stats.change)
						or "N/A",

					description = "Percentage points",
					color = delta_color(stats.change),
				},
			},
		},

		{ type = "space" },
	}

	if #stats.points >= 2 then
		result[#result + 1] = {
			type = "chart",
			title = "DUPLICATION TREND",

			points = stats.points,

			height = 8,
			color = "cyan",

			min = 0,
			format = percent,
		}
	else
		result[#result + 1] = {
			type = "text",
			text = "  At least two snapshots are required",
			color = "muted",
		}
	end

	result[#result + 1] = {
		type = "space",
	}

	result[#result + 1] = {
		type = "heading",
		text = "SAVED SNAPSHOTS",
	}

	result[#result + 1] = {
		type = "table",
		id = "duplicate_snapshots",

		source = "data",

		sortable = true,
		filterable = true,

		sort = "newest",
		sort_modes = sorts,

		compare = compare,
		filter = matches,

		row_id = "id",

		columns = {
			{
				key = "name",
				label = "SNAPSHOT",
				flex = 1,
			},
			{
				key = "timestamp",
				label = "DATE",
				width = 17,

				value = function(entry)
					return os.date(
						"%d.%m.%Y %H:%M",
						entry.timestamp
					)
				end,
			},
			{
				key = "git.branch",
				label = "BRANCH",
				width = 24,
			},
			{
				key = "group_count",
				label = "GROUPS",
				width = 8,
				align = "right",
			},
			{
				key = "duplicated_lines",
				label = "LINES",
				width = 8,
				align = "right",
			},
			{
				key = "density",
				label = "DENSITY",
				width = 10,
				align = "right",

				value = function(entry)
					return percent(entry.density)
				end,

				color = function(_, entry)
					return density_color(entry.density)
				end,
			},
			{
				key = "delta",
				label = "DELTA",
				width = 11,
				align = "right",

				value = function(entry)
					return format_delta(
						stats.deltas[entry.id]
					)
				end,

				color = function(_, entry)
					return delta_color(
						stats.deltas[entry.id]
					)
				end,
			},
		},

		on_select = function(entry)
			snapshot.open(context.root, entry)
		end,
	}

	return result
end

function M.tab(result)
	local root = result.root

	return {
		id = "history",
		label = "History",

		data = {
			load = function()
				return history.list(root)
			end,

			identity = "id",
		},

		footer = "Tab Switch | Enter Open | a Save"
			.. " | n Rename | d Delete"
			.. " | c Compare | e Export"
			.. " | s Sort | f Filter"
			.. " | r Refresh | q Close",
		components = components,

		actions = {
			a = {
				async = true,
				refresh = true,

				handler = function(_, context, done)
					vim.ui.input({
						prompt = "Snapshot name: ",

						default = os.date(
							"%Y-%m-%d %H:%M:%S"
						),
					}, function(name)
						if name == nil
							or not context.application:valid() then
							done(false)
							return
						end

						name = vim.trim(name)

						if name == "" then
							done(
								false,
								"Snapshot name is empty"
							)
							return
						end

						local saved, err = history.save(
							root,
							result,
							{
								name = name,

								settings = result.settings
									or config.get(),

								git = result.git,
							}
						)

						if not saved then
							done(false, err)
							return
						end

						vim.notify(
							"Snapshot saved: " .. saved.name,
							vim.log.levels.INFO
						)

						done(true)
					end)
				end,
			},

			n = {
				target = "selected",
				async = true,
				refresh = true,

				handler = function(entry, context, done)
					vim.ui.input({
						prompt = "Snapshot name: ",
						default = entry.name or "",
					}, function(name)
						if name == nil
							or not context.application:valid() then
							done(false)
							return
						end

						local ok, err = history.rename(
							root,
							entry.id,
							name
						)

						done(ok, err)
					end)
				end,
			},

			d = {
				target = "selected",
				confirm = "Delete selected snapshot?",
				refresh = true,

				handler = function(entry)
					return history.delete(
						root,
						entry.id
					)
				end,
			},

			e = {
				target = "selected",
				async = true,

				handler = function(entry, _, done)
					export.snapshot(root, entry, done)
				end,
			},

			c = {
				target = "selected",
				async = true,

				handler = function(entry, context, done)
					comparison.select(
						root,
						entry,
						context.data,
						done
					)
				end,
			},
		},
	}
end

return M
