local M = {}

local history = require("go_tools.duplicates.storage.history")
local snapshot = require("go_tools.duplicates.ui.snapshot")

local sorts = {
	{ label = "Newest",           value = "newest" },
	{ label = "Oldest",           value = "oldest" },
	{ label = "Name",             value = "name" },
	{ label = "Density",          value = "density" },
	{ label = "Groups",           value = "groups" },
	{ label = "Duplicated lines", value = "lines" },
}

local function compare(a, b, mode)
	local fields = {
		density = "density",
		groups = "group_count",
		lines = "duplicated_lines",
	}

	local av
	local bv

	if mode == "name" then
		av = (a.name or ""):lower()
		bv = (b.name or ""):lower()
	else
		local field = fields[mode] or "timestamp"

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

local function format_density(entry)
	return string.format(
		"%.2f%%",
		entry.density or 0
	)
end

local function components(context)
	local entries = context.data or {}

	local latest
	local best

	for _, entry in ipairs(entries) do
		if not latest
			or entry.timestamp > latest.timestamp then
			latest = entry
		end

		if not best
			or (entry.density or 0)
			< (best.density or 0) then
			best = entry
		end
	end

	return {
		{
			type = "heading",
			text = "DUPLICATION HISTORY",
		},
		{
			type = "cards",
			columns = 3,

			items = {
				{
					label = "Snapshots",
					value = #entries,
					color = "cyan",
				},
				{
					label = "Latest density",
					value = latest
						and format_density(latest)
						or "N/A",
					color = "yellow",
				},
				{
					label = "Best density",
					value = best
						and format_density(best)
						or "N/A",
					color = "green",
				},
			},
		},
		{
			type = "space",
		},
		{
			type = "table",
			id = "duplicate_snapshots",

			source = "data",

			sortable = true,
			sort = "newest",
			sort_modes = sorts,
			compare = compare,
			footer = "Tab Switch | Enter Open | a Save"
				.. " | n Rename | d Delete"
				.. " | s Sort | r Refresh | q Close",
			on_select = function()
				snapshot.open(context.root, entry)
			end,

			columns = {
				{
					key = "name",
					label = "SNAPSHOT",
					flex = 1,
				},
				{
					key = "timestamp",
					label = "DATE",
					width = 19,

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
					width = 14,
				},
				{
					key = "group_count",
					label = "GROUPS",
					width = 10,
					align = "right",
				},
				{
					key = "duplicated_lines",
					label = "LINES",
					width = 10,
					align = "right",
				},
				{
					key = "density",
					label = "DENSITY",
					width = 12,
					align = "right",
					value = format_density,
				},
			},
		},
	}
end

function M.tab(root)
	return {
		id = "history",
		label = "History",

		data = {
			load = function()
				return history.list(root)
			end,

			identity = "id",
		},

		footer = "Tab Switch | n Rename | d Delete"
			.. " | s Sort | r Refresh | q Close",

		components = components,

		actions = {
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
		},
	}
end

return M
