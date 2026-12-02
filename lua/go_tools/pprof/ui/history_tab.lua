local M = {}

local history = require("go_tools.pprof.history")
local format = require("go_tools.pprof.ui.format")

local function collect(session)
	local profiles = history.list(
		session.context.cwd
	)

	local rows = {}
	local benchmarks = {}
	local bytes = 0

	for _, profile in ipairs(profiles) do
		local size = history.get_size(profile)

		bytes = bytes + size
		benchmarks[profile.benchmark] = true

		rows[#rows + 1] = {
			id = profile.directory,

			benchmark = profile.benchmark,
			kind = profile.kind.name,
			created_at = profile.created_at,
			size = size,

			active = profile.directory
				== session.context.directory,

			profile = profile,
		}
	end

	return {
		rows = rows,
		bytes = bytes,
		benchmarks = vim.tbl_count(benchmarks),
	}
end

local function columns()
	return {
		{
			key = "created_at",
			label = "DATE",
			width = 21,

			format = function(value)
				return os.date(
					"%Y-%m-%d %H:%M:%S",
					value
				)
			end,

			color = "muted",
		},
		{
			key = "benchmark",
			label = "BENCHMARK",
			flex = 1,

			color = function(_, row)
				return row.active
					and "cyan"
					or "text"
			end,
		},
		{
			key = "kind",
			label = "PROFILE",
			width = 18,
			color = "purple",
		},
		{
			key = "size",
			label = "SIZE",
			width = 13,
			align = "right",

			format = history.format_size,
		},
		{
			key = "active",
			label = "ACTIVE",
			width = 8,

			sortable = false,

			format = function(value)
				return value and "●" or ""
			end,

			color = "green",
		},
	}
end

function M.components(session, callbacks)
	local data = collect(session)

	return {
		{
			type = "cards",
			columns = 3,
			large = true,

			items = {
				{
					label = "Saved profiles",
					value = #data.rows,
					color = "cyan",
				},
				{
					label = "Storage",
					value = history.format_size(
						data.bytes
					),
					color = "blue",
				},
				{
					label = "Benchmarks",
					value = data.benchmarks,
					color = "purple",
				},
			},
		},

		{ type = "space" },

		{
			type = "table",
			id = "pprof_history",
			title = "SAVED PROFILES",

			rows = data.rows,
			row_id = "id",
			columns = columns(),

			sortable = true,
			filterable = true,

			sort = "created_at",
			descending = true,

			on_select = function(row)
				callbacks.load_profile(row.profile)
			end,
		},
	}
end

function M.tab(session, callbacks)
	return {
		id = "history",
		label = "History",
		navigation = "selectable",

		components = function()
			return M.components(
				session,
				callbacks
			)
		end,

		actions = {
			r = {
				handler = function()
					return true
				end,
			},

			D = {
				target = "selected",

				confirm = "Delete selected profile?",

				handler = function(row)
					if row.active then
						vim.notify(
							"Cannot delete active profile",
							vim.log.levels.WARN
						)

						return false
					end

					local ok, err = history.remove(
						row.profile
					)

					if not ok then
						return false, err
					end

					vim.notify("Profile deleted")

					return true
				end,
			},
		},

		footer = function()
			return "Tab Switch | Enter Load"
				.. " | D Delete | r Refresh"
				.. " | s Sort | f Filter"
				.. callbacks.footer()
		end,
	}
end

return M
