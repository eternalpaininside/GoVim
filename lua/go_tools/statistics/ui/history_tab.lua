local M = {}

local history = require("go_tools.statistics.history")

local function delta(value)
	return value == nil and "N/A"
		or string.format("%+d", value)
end

local function delta_color(value)
	if not value or value == 0 then
		return "muted"
	end

	return value > 0 and "cyan" or "purple"
end

local function date(entry)
	return os.date(
		"%d.%m.%Y %H:%M",
		entry.timestamp
	)
end

local function build_statistics(entries)
	local stats = {
		points = {},
		deltas = {},
		latest = entries[1],
		peak = nil,
		change = nil,
	}

	local previous

	-- History.list возвращает снимки
	-- от новых к старым.
	for index = #entries, 1, -1 do
		local entry = entries[index]
		local code = entry.totals.code

		if type(code) == "number" then
			stats.points[#stats.points + 1] = {
				value = code,

				label = os.date(
					"%d.%m %H:%M",
					entry.timestamp
				),
			}

			stats.peak = math.max(
				stats.peak or code,
				code
			)

			if previous ~= nil then
				stats.deltas[entry.id] =
					code - previous
			end

			previous = code
		end
	end

	if #stats.points >= 2 then
		stats.change =
			stats.points[#stats.points].value
			- stats.points[1].value
	end

	return stats
end

local function matches(entry, query)
	local git = entry.git or {}

	local text = table.concat({
		entry.name or "",
		entry.id,
		git.branch or "",
		git.commit or "",
		date(entry),
	}, " "):lower()

	return text:find(
		tostring(query or ""):lower(),
		1,
		true
	) ~= nil
end

local function components(context, callbacks)
	local entries = context.data or {}
	local stats = build_statistics(entries)

	local result = {
		{
			type = "heading",
			text = "PROJECT HISTORY",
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
					label = "Latest LOC",

					value = stats.latest
						and stats.latest.totals.code
						or "N/A",

					color = "blue",
				},
				{
					label = "Peak LOC",
					value = stats.peak or "N/A",
					color = "purple",
				},
				{
					label = "LOC change",
					value = delta(stats.change),
					color = delta_color(stats.change),
				},
			},
		},

		{ type = "space" },
	}

	if #stats.points >= 2 then
		result[#result + 1] = {
			type = "chart",
			title = "PROJECT GROWTH",

			points = stats.points,

			height = 8,
			color = "cyan",

			format = function(value)
				return string.format("%.0f", value)
			end,
		}
	else
		result[#result + 1] = {
			type = "text",
			text = "  At least two snapshots are required",
			color = "muted",
		}
	end

	vim.list_extend(result, {
		{ type = "space" },

		{
			type = "heading",
			text = "SAVED SNAPSHOTS",
		},

		{
			type = "table",
			id = "statistics_snapshots",

			source = "data",

			sortable = true,
			filterable = true,

			sort = "timestamp",
			descending = true,

			filter = matches,
			row_id = "id",

			columns = {
				{
					key = "name",
					label = "SNAPSHOT",
					flex = 1,

					value = function(entry)
						return entry.name or "Snapshot"
					end,
				},
				{
					key = "timestamp",
					label = "DATE",
					width = 17,

					format = function(value)
						return os.date(
							"%d.%m.%Y %H:%M",
							value
						)
					end,
				},
				{
					key = "git.branch",
					label = "BRANCH",
					width = 20,
					color = "purple",
				},
				{
					key = "totals.files",
					label = "FILES",
					width = 8,
					align = "right",
				},
				{
					key = "totals.code",
					label = "LOC",
					width = 10,
					align = "right",
					color = "cyan",
				},
				{
					key = "delta",
					label = "DELTA",
					width = 10,
					align = "right",

					sortable = false,

					value = function(entry)
						return delta(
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
				if callbacks.open_snapshot then
					callbacks.open_snapshot(
						entry,
						context
					)
				end
			end,
		},
	})

	return result
end

function M.tab(result, callbacks)
	callbacks = callbacks or {}
	local function current_result()
		if type(result) == "function" then
			return result()
		end

		return result
	end

	return {
		id = "history",
		label = "History",
		navigation = "selectable",

		data = {
			load = function()
				return history.list(current_result().root)
			end,

			identity = "id",
		},

		components = function(context)
			return components(context, callbacks)
		end,

		footer = "Tab Switch | Enter Expand/Open"
			.. " | o Source | s Sort | d Direction"
			.. " | f Filter | F Reset | q Close",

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

						local ok, err = history.save(
							result,
							name ~= "" and name or nil
						)

						done(ok, err)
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

						name = vim.trim(name)

						local ok, err = history.rename(
							entry,
							name ~= "" and name or nil
						)

						done(ok, err)
					end)
				end,
			},

			D = {
				target = "selected",
				confirm = "Delete selected snapshot?",
				refresh = true,

				handler = function(entry)
					return history.delete(entry)
				end,
			},

			c = {
				target = "selected",
				async = true,

				handler = function(entry, context, done)
					if callbacks.compare then
						callbacks.compare(
							entry,
							context,
							done
						)
					else
						done(false)
					end
				end,
			},
		},
	}
end

return M
