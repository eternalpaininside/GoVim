local M = {}

local ui = require("go_tools.duplicates.ui")
local groups_view = require(
	"go_tools.duplicates.groups_view"
)
local files_view = require(
	"go_tools.duplicates.files_view"
)
local packages_view = require(
	"go_tools.duplicates.packages_view"
)
local history_view = require(
	"go_tools.duplicates.history_view"
)
local comparison_view = require(
	"go_tools.duplicates.comparison_view"
)

local function project_name(root)
	return vim.fs.basename(root) or root
end

local function header(document, result, tab)
	ui.tab_bar(document, tab)

	ui.segments(document, {
		{ "  Project: ", "muted" },
		{
			project_name(result.root),
			"blue",
		},
	})

	if result.timestamp then
		ui.segments(document, {
			{ "  Analyzed: ", "muted" },
			{
				os.date(
					"%d.%m.%Y %H:%M:%S",
					result.timestamp
				),
				"text",
			},
		})
	end
end

local function overview_cards(document, stats)
	ui.heading(document, "Project overview")

	ui.big_cards(document, {
		{
			"Duplication (%)",
			stats.density,
			ui.density_color(stats.density),
		},
		{
			"Groups",
			stats.group_count,
			"blue",
		},
		{
			"Occurrences",
			stats.occurrence_count,
			"purple",
		},
		{
			"Duplicated lines",
			stats.duplicated_lines,
			"cyan",
		},
		{
			"Affected files",
			stats.affected_files,
			"yellow",
		},
		{
			"Similarity (%)",
			stats.average_similarity * 100,
			ui.similarity_color(
				stats.average_similarity
			),
		},
	})
end

local function overview_density(document, stats)
	ui.heading(document, "Duplication density")

	ui.density_bar(
		document,
		"Line density",
		stats.density
	)

	ui.add(document, "")

	ui.density_bar(
		document,
		"Token density",
		stats.token_density
	)

	ui.add(document, "")

	ui.metric(
		document,
		"Total lines",
		ui.number(stats.total_lines)
	)

	ui.metric(
		document,
		"Duplicated lines",
		ui.number(stats.duplicated_lines),
		"yellow"
	)

	ui.metric(
		document,
		"Total tokens",
		ui.number(stats.total_tokens)
	)

	ui.metric(
		document,
		"Duplicated tokens",
		ui.number(stats.duplicated_tokens),
		"yellow"
	)
end

local function overview_distribution(document, stats)
	ui.heading(document, "Duplicate distribution")

	ui.distribution(document, stats.kinds)

	ui.add(document, "")

	ui.metric(
		document,
		"Duplicate pairs",
		ui.number(stats.pair_count)
	)

	ui.metric(
		document,
		"Average similarity",
		ui.similarity(stats.average_similarity),
		ui.similarity_color(
			stats.average_similarity
		)
	)
end

local function overview_largest_group(document, stats)
	ui.heading(document, "Largest duplicate group")

	local group = stats.largest_group

	if not group then
		ui.empty(document, "No duplicate groups")
		return
	end

	ui.metric(
		document,
		"Type",
		ui.kind_label(group.kind),
		ui.kind_color(group.kind)
	)

	ui.metric(
		document,
		"Occurrences",
		ui.number(group.occurrence_count),
		"purple"
	)

	ui.metric(
		document,
		"Pairs",
		ui.number(group.pair_count)
	)

	ui.metric(
		document,
		"Minimum similarity",
		ui.similarity(group.min_similarity),
		ui.similarity_color(group.min_similarity)
	)

	ui.metric(
		document,
		"Maximum similarity",
		ui.similarity(group.max_similarity),
		ui.similarity_color(group.max_similarity)
	)

	ui.metric(
		document,
		"Token range",
		string.format(
			"%s - %s",
			ui.number(group.min_tokens),
			ui.number(group.max_tokens)
		)
	)

	ui.add(document, "")

	ui.add(
		document,
		"  Open duplicate group",
		"blue",
		{
			kind = "group",
			group = group,
		},
		"overview:largest_group"
	)
end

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

local function overview_files(document, stats)
	ui.heading(document, "Most affected files")

	local files = affected_entries(
		stats.files,
		10
	)

	if #files == 0 then
		ui.empty(document, "No affected files")
		return
	end

	local columns = ui.columns(document, {
		{
			name = "File",
			color = "text",
		},
		{
			name = "Lines",
			width = 10,
			right = true,
		},
		{
			name = "Duplicated",
			width = 12,
			right = true,
		},
		{
			name = "Density",
			width = 10,
			right = true,
		},
	})

	if not columns then
		ui.empty(document, "Window is too narrow")
		return
	end

	ui.table_header(document, columns)

	for _, file in ipairs(files) do
		columns[4].color = ui.density_color(
			file.density
		)

		ui.table_row(document, columns, {
			file.relative_path or file.path,
			ui.number(file.total_lines),
			ui.number(file.duplicated_lines),
			ui.percent(file.density),
		}, {
			kind = "file",
			file = file,
		}, "overview:file:" .. file.path)
	end
end

local function overview_packages(document, stats)
	ui.heading(document, "Most affected packages")

	local packages = affected_entries(
		stats.packages,
		10
	)

	if #packages == 0 then
		ui.empty(document, "No affected packages")
		return
	end

	local columns = ui.columns(document, {
		{
			name = "Package",
			color = "text",
		},
		{
			name = "Files",
			width = 8,
			right = true,
		},
		{
			name = "Duplicated",
			width = 12,
			right = true,
		},
		{
			name = "Density",
			width = 10,
			right = true,
		},
	})

	if not columns then
		ui.empty(document, "Window is too narrow")
		return
	end

	ui.table_header(document, columns)

	for _, package in ipairs(packages) do
		columns[4].color = ui.density_color(
			package.density
		)

		ui.table_row(document, columns, {
			package.name,
			ui.number(package.files),
			ui.number(package.duplicated_lines),
			ui.percent(package.density),
		}, {
			kind = "package",
			package = package,
		}, "overview:package:" .. package.name)
	end
end

local function overview_analysis(document, result)
	ui.heading(document, "Analysis information")

	local stats = result.statistics
	local cache = result.cache or {}

	ui.metric(
		document,
		"Analyzed files",
		ui.number(stats.total_files)
	)

	ui.metric(
		document,
		"Affected files",
		ui.number(stats.affected_files),
		"yellow"
	)

	ui.metric(
		document,
		"Skipped invalid files",
		ui.number(stats.skipped_files),
		stats.skipped_files > 0
		and "yellow"
		or "muted"
	)

	if cache.cached ~= nil
		and cache.parsed ~= nil then
		local cached = cache.cached
		local parsed = cache.parsed
		local total = cached + parsed

		local hit_rate = total > 0
			and cached / total * 100
			or nil

		ui.add(document, "")

		ui.metric(
			document,
			"Cached files",
			ui.number(cached),
			"green"
		)

		ui.metric(
			document,
			"Parsed files",
			ui.number(parsed),
			"cyan"
		)

		ui.metric(
			document,
			"Cache hit rate",
			ui.percent(hit_rate),
			hit_rate and "green" or "muted"
		)
	end

	if result.duration_ms ~= nil then
		ui.metric(
			document,
			"Analysis time",
			string.format(
				"%.2f ms",
				result.duration_ms
			),
			"cyan"
		)
	end
end

function M.overview(document, result)
	local stats = result.statistics

	overview_cards(document, stats)
	overview_density(document, stats)
	overview_distribution(document, stats)
	overview_largest_group(document, stats)
	overview_files(document, stats)
	overview_packages(document, stats)
	overview_analysis(document, result)
end

function M.build_document(result, tab, width, state)
	local document = ui.new(width)

	header(document, result, tab)

	if tab == "overview" then
		M.overview(document, result)
	elseif tab == "groups" then
		groups_view.render(
			document,
			result,
			state and state.groups
		)
	elseif tab == "files" then
		files_view.render(
			document,
			result,
			state and state.files
		)
	elseif tab == "packages" then
		packages_view.render(
			document,
			result,
			state and state.packages
		)
	elseif tab == "history" then
		history_view.render(
			document,
			result,
			state and state.history
		)
	else
		local index = ui.tab_index(tab)

		ui.heading(
			document,
			ui.tabs[index].label
		)

		ui.empty(
			document,
			"This tab is not implemented yet"
		)
	end

	return document
end

function M.open(result, callbacks, initial_tab)
	assert(type(result) == "table")
	assert(type(result.root) == "string")
	assert(type(result.statistics) == "table")

	callbacks = callbacks or {}

	local state = {
		result = result,
		tab = initial_tab or "overview",
		document = nil,
		refreshing = false,
		selected = {},

		groups = groups_view.new_state(),
		files = files_view.new_state(),
		packages = packages_view.new_state(),
		history = history_view.new_state(),
	}

	local source_window = vim.api.nvim_get_current_win()

	local window = ui.window(
		" Duplicate Detection "
	)

	local function valid()
		return vim.api.nvim_win_is_valid(window.win)
			and vim.api.nvim_buf_is_valid(window.buf)
	end

	local function selected_id()
		if not valid() or not state.document then
			return nil
		end

		local row = vim.api.nvim_win_get_cursor(
			window.win
		)[1]

		return state.document.ids[row]
	end

	local function selected_action()
		if not valid() or not state.document then
			return nil
		end

		local row = vim.api.nvim_win_get_cursor(
			window.win
		)[1]

		return state.document.actions[row]
	end

	local function render(id)
		if not valid() then
			return
		end

		local width = math.max(
			1,
			vim.api.nvim_win_get_width(window.win) - 2
		)

		state.document = M.build_document(
			state.result,
			state.tab,
			width,
			state
		)

		ui.render(
			window,
			state.document,
			id
		)

		local footer =
		"Tab Switch · Enter Open · c Compare ·  r Refresh · q Close"

		if state.tab == "groups"
			or state.tab == "files"
			or state.tab == "packages" then
			footer = "Enter Expand · o Source · f Filter"
				.. " · / Search · s Sort · d Direction"
				.. " · zR Expand all · zM Collapse all"
				.. " · q Close"
		elseif state.tab == "history" then
			footer = "Enter Expand · S Save · c Compare"
				.. " · R Rename · D Delete · e Export"
				.. " · / Search · s Sort · r Reload"
				.. " · q Close"
		end

		if state.refreshing then
			footer = "Analyzing project..."
		end

		ui.footer(window, footer)
	end

	local function switch_tab(tab)
		if not valid() or state.tab == tab then
			return
		end

		state.selected[state.tab] = selected_id()

		state.tab = tab

		vim.api.nvim_win_set_cursor(
			window.win,
			{ 1, 0 }
		)

		render(state.selected[tab])
	end

	local function refresh()
		if state.refreshing then
			return
		end

		if not callbacks.refresh then
			vim.notify(
				"Refresh callback is not configured",
				vim.log.levels.INFO
			)

			return
		end

		state.refreshing = true

		render(selected_id())

		local finished = false

		local function complete(updated, err)
			if finished then
				return
			end

			finished = true

			vim.schedule(function()
				state.refreshing = false

				if not valid() then
					return
				end

				if updated then
					state.result = updated

					history_view.reload(
						state.history,
						updated.root
					)
				else
					vim.notify(
						tostring(err or "Analysis failed"),
						vim.log.levels.ERROR
					)
				end

				render(selected_id())
			end)
		end

		local ok, err = pcall(
			callbacks.refresh,
			state.result.root,
			complete
		)

		if not ok then
			complete(nil, err)
		end
	end

	local function jump(occurrence)
		if not occurrence then
			return
		end

		local path = occurrence.path

		if not path then
			path = vim.fs.joinpath(
				state.result.root,
				occurrence.relative_path
			)
		end

		if vim.fn.filereadable(path) ~= 1 then
			vim.notify(
				"Source file not found: " .. path,
				vim.log.levels.WARN
			)

			return
		end

		window:close()

		if vim.api.nvim_win_is_valid(source_window) then
			vim.api.nvim_set_current_win(
				source_window
			)
		end

		vim.cmd.edit(vim.fn.fnameescape(path))

		local buffer = vim.api.nvim_get_current_buf()

		local row = math.max(
			1,
			math.min(
				occurrence.row + 1,
				vim.api.nvim_buf_line_count(buffer)
			)
		)

		local line = vim.api.nvim_buf_get_lines(
			buffer,
			row - 1,
			row,
			false
		)[1] or ""

		local col = math.max(
			0,
			math.min(
				occurrence.col or 0,
				#line
			)
		)

		vim.api.nvim_win_set_cursor(
			0,
			{ row, col }
		)

		vim.cmd("normal! zz")
	end

	local function activate()
		local action = selected_action()

		if not action then
			return
		end

		if action.kind == "group" then
			if state.tab == "groups" then
				groups_view.toggle(
					state.groups,
					action.group
				)

				render(selected_id())
			else
				state.groups.filter = "all"
				state.groups.search = ""

				groups_view.expand(
					state.groups,
					action.group
				)

				state.selected.groups =
					ui.group_id(action.group)

				switch_tab("groups")
			end
		elseif action.kind == "occurrence" then
			jump(action.occurrence)
		elseif action.kind == "file" then
			if state.tab == "files" then
				files_view.toggle(
					state.files,
					action.file
				)

				render(selected_id())
			else
				state.files.filter = "all"
				state.files.search = ""

				files_view.expand(
					state.files,
					action.file
				)

				state.selected.files =
					files_view.file_id(action.file)

				switch_tab("files")
			end
		elseif action.kind == "package" then
			if state.tab == "packages" then
				packages_view.toggle(
					state.packages,
					action.package
				)

				render(selected_id())
			else
				state.packages.filter = "all"
				state.packages.search = ""

				packages_view.expand(
					state.packages,
					action.package
				)

				state.selected.packages =
					packages_view.package_id(action.package)

				switch_tab("packages")
			end
		elseif action.kind == "snapshot" then
			history_view.toggle(
				state.history,
				action.entry
			)

			render(selected_id())
		end
	end

	local tab_modules = {
		groups = groups_view,
		files = files_view,
		packages = packages_view,
		history = history_view,
	}

	local function current_tab()
		return tab_modules[state.tab],
			state[state.tab]
	end

	local function filter_current()
		local module, current = current_tab()

		if not module or not module.filters then
			return
		end

		local tab = state.tab

		local labels = {
			all = "All",
			affected = "Affected",
			clean = "Clean",
			exact = "Exact",
			structural = "Structural",
			similar = "Similar",
		}

		vim.ui.select(
			module.filters,
			{
				prompt = "Filter " .. tab,

				format_item = function(item)
					return labels[item] or item
				end,
			},
			function(choice)
				if not choice or not valid() then
					return
				end

				current.filter = choice

				if state.tab == tab then
					render(selected_id())
				end
			end
		)
	end

	local function search_current()
		local module, current = current_tab()

		if not module then
			return
		end

		local tab = state.tab

		vim.ui.input({
			prompt = "Search " .. tab .. ": ",
			default = current.search,
		}, function(value)
			if value == nil or not valid() then
				return
			end

			current.search = value

			if state.tab == tab then
				render(selected_id())
			end
		end)
	end

	local function sort_current()
		local module, current = current_tab()

		if not module then
			return
		end

		local tab = state.tab

		local labels = module.sort_labels or {
			size = "Fragment size",
			occurrences = "Occurrence count",
			similarity = "Average similarity",
			type = "Duplicate type",
		}

		vim.ui.select(
			module.sorts,
			{
				prompt = "Sort " .. tab,

				format_item = function(item)
					return labels[item] or item
				end,
			},
			function(choice)
				if not choice or not valid() then
					return
				end

				current.sort = choice

				if state.tab == tab then
					render(selected_id())
				end
			end
		)
	end

	local function select_current()
		local module, current = current_tab()

		if not module then
			return {}
		end

		local stats = state.result.statistics

		if state.tab == "groups" then
			return module.select(
				state.result.groups,
				current
			)
		elseif state.tab == "files" then
			return module.select(
				stats.files,
				current
			)
		elseif state.tab == "packages" then
			return module.select(
				stats.packages,
				current,
				module.index_files(stats.files)
			)
		elseif state.tab == "history" then
			return module.select(
				current.entries,
				current
			)
		end

		return {}
	end


	local function open_source()
		local module = current_tab()

		if not module then
			return
		end

		local action = selected_action()

		if not action then
			return
		end

		if action.kind == "occurrence" then
			jump(action.occurrence)
		elseif action.kind == "group" then
			jump(action.group.occurrences[1])
		elseif action.kind == "file" then
			local index = files_view.index_occurrences(
				state.result.groups
			)

			local entries = index[action.file.path] or {}

			if entries[1] then
				jump(entries[1].occurrence)
			else
				jump({
					path = action.file.path,
					relative_path = action.file.relative_path,
					row = 0,
					col = 0,
				})
			end
		elseif action.kind == "package" then
			local index = packages_view.index_files(
				state.result.statistics.files
			)

			local files = files_view.select(
				index[action.package.name] or {},
				files_view.new_state()
			)

			local file = files[1]

			if not file then
				return
			end

			local occurrences =
				files_view.index_occurrences(
					state.result.groups
				)

			local entries = occurrences[file.path] or {}

			if entries[1] then
				jump(entries[1].occurrence)
			else
				jump({
					path = file.path,
					relative_path = file.relative_path,
					row = 0,
					col = 0,
				})
			end
		end
	end

	local function map(key, callback)
		vim.keymap.set("n", key, callback, {
			buffer = window.buf,
			silent = true,
			nowait = true,
		})
	end

	map("<Tab>", function()
		switch_tab(
			ui.next_tab(state.tab, 1)
		)
	end)

	map("<S-Tab>", function()
		switch_tab(
			ui.next_tab(state.tab, -1)
		)
	end)

	for index, tab in ipairs(ui.tabs) do
		local id = tab.id

		map(tostring(index), function()
			switch_tab(id)
		end)
	end

	map("<CR>", activate)
	map("r", function()
		if state.tab == "history" then
			history_view.reload(
				state.history,
				state.result.root
			)

			render(selected_id())
		else
			refresh()
		end
	end)
	map("f", filter_current)
	map("/", search_current)
	map("s", sort_current)
	map("o", open_source)

	map("d", function()
		local module, current = current_tab()

		if not module then
			return
		end

		current.descending = not current.descending

		render(selected_id())
	end)

	map("zR", function()
		local module, current = current_tab()

		if not module then
			return
		end

		module.expand_all(
			current,
			select_current()
		)

		render(selected_id())
	end)

	map("zM", function()
		local module, current = current_tab()

		if not module then
			return
		end

		module.collapse_all(current)

		render(selected_id())
	end)

	map("x", function()
		local module, current = current_tab()

		if not module then
			return
		end

		if module.filters then
			current.filter = "all"
		end

		current.search = ""

		render(selected_id())
	end)


	local function selected_snapshot()
		if state.tab ~= "history" then
			return nil
		end

		local action = selected_action()

		if action and action.kind == "snapshot" then
			return action.entry
		end

		return nil
	end

	local function history_complete(id)
		if valid() and state.tab == "history" then
			render(id or selected_id())
		end
	end

	map("S", function()
		if state.tab ~= "history" then
			return
		end

		if state.refreshing then
			return
		end

		history_view.save(
			state.history,
			state.result,
			history_complete
		)
	end)

	map("R", function()
		local entry = selected_snapshot()

		if entry then
			history_view.rename(
				state.history,
				entry,
				history_complete
			)
		end
	end)

	map("D", function()
		local entry = selected_snapshot()

		if entry then
			history_view.delete(
				state.history,
				entry,
				history_complete
			)
		end
	end)

	map("e", function()
		local entry = selected_snapshot()

		if entry then
			history_view.export(
				state.history,
				entry
			)
		end
	end)

	map("c", function()
		if state.tab == "history" then
			local entry = selected_snapshot()

			if entry then
				history_view.compare(
					state.history,
					entry
				)
			end

			return
		end

		local action = selected_action()

		if not action then
			return
		end

		local group
		local occurrence

		if action.kind == "group" then
			group = action.group
		elseif action.kind == "occurrence" then
			group = action.group
			occurrence = action.occurrence
		end

		if not group then
			return
		end

		comparison_view.compare(
			state.result.root,
			group,
			occurrence,
			{
				open_source = jump,
			}
		)
	end)

	map("q", function()
		window:close()
	end)

	local augroup = vim.api.nvim_create_augroup(
		"DuplicateView_" .. window.buf,
		{ clear = true }
	)

	vim.api.nvim_create_autocmd("VimResized", {
		group = augroup,

		callback = function()
			vim.schedule(function()
				if valid() then
					render(selected_id())
				end
			end)
		end,
	})

	vim.api.nvim_create_autocmd("BufWipeout", {
		group = augroup,
		buffer = window.buf,
		once = true,

		callback = function()
			pcall(
				vim.api.nvim_del_augroup_by_id,
				augroup
			)
		end,
	})

	render()

	return {
		window = window,
		state = state,

		render = function()
			render(selected_id())
		end,

		switch_tab = switch_tab,
		refresh = refresh,
	}
end

return M
