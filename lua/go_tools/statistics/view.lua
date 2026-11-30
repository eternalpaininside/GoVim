local model = require("go_tools.statistics.aggregator")
local identity = model.identity
local sorted = model.sort_entries
local matches = model.matches_filter

local M = {}

local ui = require("go_tools.statistics.ui")
local config = require("go_tools.statistics.config")
local history = require("go_tools.statistics.history")

local tabs = {
	"Overview",
	"Packages",
	"Files",
	"History",
}

local sort_labels = {
	name = "Name",
	code = "Code lines",
	lines = "Total lines",
	comments = "Comments",
	complexity = "Complexity",
	size = "Size",
}

local function percent(value)
	return string.format("%.2f%%", value or 0)
end

local function decimal(value)
	return string.format("%.2f", value or 0)
end

function M.open(result, callbacks, initial_tab)
	local options = config.get()

	local state = {
		result = result,
		tab = 1,
		sort = options.default_sort,
		descending = options.descending,
		filter = "",
		expanded = {},
		document = nil,
	}

	for index, tab in ipairs(tabs) do
		if tab == (initial_tab or options.default_tab) then
			state.tab = index
		end
	end

    local function jump(path, row, col, screen)
        require("core.ui").source({ path = path, root = state.result.root, row = row, col = col,
            error = "Source file no longer exists", screen = screen })
    end
    local function header()
        return { { type = "segments", items = {
            { "  " }, { vim.fs.basename(state.result.root), "title" }, { "  ·  ", "muted" },
            { state.result.git and state.result.git.branch or "No Git", "purple" }, { "  ·  ", "muted" },
            { os.date("%Y-%m-%d %H:%M", state.result.timestamp), "muted" },
        } }, { type = "separator" } }
    end

    local function symbol_details(file)
        return {
            { type = "text", text = "      No declarations", color = "muted", visible = #(file.symbols or {}) == 0 },
            { type = "entries", items = file.symbols or {},
                segments = function(symbol) return {
                    { "      " .. ui.fit(symbol.kind, 12), "purple" }, { symbol.name, "text" },
                    { "  Length: ", "muted" }, { tostring(symbol.length), "cyan" },
                    { "  CC: ", "muted" }, { tostring(symbol.complexity or "—"), "yellow" },
                } end,
                action = function(symbol) return { jump = function(screen) jump(file.path, symbol.row, symbol.col, screen) end } end,
                row_id = function(symbol) return "symbol:" .. file.path .. ":" .. symbol.row .. ":" .. symbol.col end,
            },
        }
    end
    local function metric_columns(label)
        return {
            { key = "path", label = label, flex = 1 },
            { key = "code", label = "Code", width = 9, align = "right", format = "number", color = "cyan" },
            { key = "comments", label = "Comments", width = 10, align = "right", format = "number", color = "green" },
            { key = "blank", label = "Blank", width = 8, align = "right", format = "number", color = "muted" },
            { key = "complexity", label = "CC", width = 8, align = "right", format = "number", color = "yellow" },
        }
    end
    local function file_table(id, entries, nested)
        local columns = metric_columns(nested and "File / Declaration" or "File")
        columns[1].value = function(file) return nested and vim.fs.basename(file.path) or file.path end
        return { type = "table", id = id, row_id = "path", controls = false, columns = columns,
            rows = function()
                local rows = {}
                for _, file in ipairs(sorted(entries, state)) do
                    if nested or matches(state, file.path) then rows[#rows + 1] = file end
                end
                return rows
            end,
            expandable = true, details = function(file) return symbol_details(file) end,
            on_open = function(file, screen) if file then jump(file.path, nil, nil, screen) end end,
        }
    end
    local function sort_header()
        return { { type = "segments", items = {
            { "  Sort: ", "muted" }, { sort_labels[state.sort] or state.sort, "cyan" },
            { "   Direction: ", "muted" }, { state.descending and "↓ Descending" or "↑ Ascending", "yellow" },
            { "   Filter: ", "muted" }, { state.filter ~= "" and state.filter or "All", "text" },
        } }, { type = "text", text = "  CC = Cyclomatic complexity (sum)", color = "muted" } }
    end
    local function packages()
        local columns = metric_columns("Package / File")
        columns[1].value = function(package) return package.path .. " (" .. package.name .. ")" end
        columns[1].color = "blue"
        return { { type = "group", items = sort_header() }, { type = "table", id = "packages", row_id = identity, controls = false,
            columns = columns, expandable = true,
            rows = function()
                local rows = {}
                for _, package in ipairs(sorted(state.result.packages, state)) do
                    local visible = matches(state, package.path .. " (" .. package.name .. ")")
                    for _, file in ipairs(package.entries) do visible = visible or matches(state, file.path) end
                    if visible then rows[#rows + 1] = package end
                end
                return rows
            end,
            details = function(package)
                local entries = {}
                local all = matches(state, package.path .. " (" .. package.name .. ")")
                for _, file in ipairs(package.entries) do
                    if all or matches(state, file.path) then entries[#entries + 1] = file end
                end
                return { file_table("package-files:" .. identity(package), entries, true) }
            end,
        } }
    end
    local function files()
        return { { type = "group", items = sort_header() }, file_table("files", state.result.files) }
    end

    local function overview()
        local data, totals = state.result, state.result.totals
        return {
            { type = "heading", text = "Project overview" },
            { type = "big_cards", items = {
                { "Total lines", totals.lines, "cyan" }, { "Code lines", totals.code, "blue" },
                { "Comment lines", totals.comments, "green" }, { "Blank lines", totals.blank, "muted" },
                { "Files", totals.files, "purple" }, { "Packages", totals.packages, "purple" },
            } },
            { type = "segments", items = { { "  Directories: ", "muted" }, { ui.number(totals.directories), "text" },
                { "    Source size: ", "muted" }, { string.format("%.2f KiB", totals.size / 1024), "text" } } },
            { type = "heading", text = "Language distribution" },
            { type = "custom", render = function(doc) ui.language_distribution(doc, data.languages) end },
            { type = "heading", text = "Go declarations" },
            { type = "cards", items = {
                { "Functions", totals.functions }, { "Methods", totals.methods }, { "Structs", totals.structs },
                { "Interfaces", totals.interfaces }, { "Other types", totals.types }, { "Constants", totals.constants },
                { "Variables", totals.variables }, { "Tests", totals.tests, "green" },
                { "Benchmarks", totals.benchmarks, "green" }, { "Fuzz tests", totals.fuzz_tests, "green" },
            } },
            { type = "heading", text = "Code metrics" },
            { type = "cards", items = {
                { "Average complexity", decimal(totals.average_complexity), "yellow" },
                { "Maximum complexity", totals.max_complexity, "yellow" },
                { "Average function length", decimal(totals.average_function_length) },
                { "Maximum function length", totals.max_function_length }, { "Comment ratio", percent(totals.comment_ratio), "green" },
                { "Test-to-code ratio", totals.test_ratio_available and percent(totals.test_ratio) or "N/A", "purple" },
            } },
            { type = "group", visible = data.dependencies ~= nil, items = function()
                local d = data.dependencies
                return { { type = "heading", text = "Dependencies" }, { type = "cards", items = {
                    { "Direct", d.direct }, { "Indirect", d.indirect }, { "Total", d.total },
                } } }
            end },
            { type = "group", visible = data.git ~= nil, items = function()
                local git = data.git
                return { { type = "heading", text = "Git statistics" }, { type = "cards", items = {
                    { "Commits", git.commits }, { "Authors", git.authors },
                    { "Working tree", git.dirty == nil and "N/A" or git.dirty and "Modified" or "Clean", git.dirty and "yellow" or "green" },
                } }, { type = "segments", items = { { "  Branch: ", "muted" }, { git.branch or "N/A", "purple" },
                    { "    Commit: ", "muted" }, { git.commit or "N/A", "text" } } } }
            end },
            { type = "table", id = "largest", title = "Largest files", controls = false, row_id = "path",
                rows = vim.list_slice(data.largest_files, 1, 10), columns = {
                    { key = "path", label = "File", flex = 1 },
                    { key = "code", label = "Code", width = 10, align = "right", format = "number", color = "cyan" },
                    { key = "lines", label = "Total", width = 10, align = "right", format = "number", color = "muted" },
                }, on_select = function(file, screen) jump(file.path, nil, nil, screen) end },
            { type = "table", id = "complex", title = "Most complex functions", controls = false,
                row_id = function(symbol) return symbol.path .. ":" .. symbol.row end,
                rows = vim.list_slice(data.complex_functions, 1, 10), columns = {
                    { key = "name", label = "Function / Location", flex = 1,
                        value = function(symbol) return symbol.name .. "  ·  " .. symbol.path .. ":" .. symbol.row end },
                    { key = "complexity", label = "CC", width = 9, align = "right", format = "number", color = "yellow" },
                    { key = "length", label = "Length", width = 9, align = "right", format = "number", color = "cyan" },
                }, on_select = function(symbol, screen) jump(symbol.path, symbol.row, symbol.col, screen) end },
            { type = "heading", text = "Analysis information" },
            { type = "cards", items = {
                { "Analyzed files", data.report.scanned or 0 }, { "Cached files", data.report.cached or 0, "green" },
                { "Skipped files", data.report.skipped or 0 }, { "Unparsed files", #data.unparsed, "yellow" },
                { "Errors", #(data.report.errors or {}), "red" },
            } },
            { type = "lines", color = "red", items = function()
                local lines = {}
                for _, failure in ipairs(data.report.errors or {}) do lines[#lines + 1] = "  " .. failure.path .. ": " .. failure.message end
                return lines
            end },
        }
    end
    local function history_view()
        local snapshots = history.list(state.result.root)
        local points, deltas = {}, {}
        for index = #snapshots, 1, -1 do
            local entry, older = snapshots[index], snapshots[index + 1]
            points[#points + 1] = { value = entry.totals.code, label = os.date("%d %b", entry.timestamp) }
            deltas[entry.id] = older and entry.totals.code - older.totals.code or nil
        end
        local component = { type = "table", id = "snapshots", title = "Snapshots", rows = snapshots,
            controls = false, columns = {
                { key = "timestamp", label = "Date", width = 20, color = "muted", format = function(value) return os.date("%Y-%m-%d %H:%M", value) end },
                { key = "name", label = "Name", flex = 1, value = function(entry) return entry.name or "Snapshot" end },
                { key = "code", label = "Code", width = 10, align = "right", format = "number", color = "cyan", value = function(entry) return entry.totals.code end },
                { key = "delta", label = "Delta", width = 10, align = "right", value = function(entry) return deltas[entry.id] end,
                    format = function(value) return value and ui.delta(value) or "—" end,
                    color = function(value) return value and (value > 0 and "green" or value < 0 and "yellow") or "muted" end },
                { key = "commit", label = "Commit", width = 11, color = "purple", value = function(entry) return entry.git and entry.git.commit or "—" end },
            }, row_actions = function(entry) return { snapshot = entry } end,
            on_select = { replace = function(entry) return history.load(entry) end, tab = 1, refresh = true },
        }
        return { { type = "heading", text = "Project growth · Code lines" },
            { type = "chart", data = points, height = 8 }, component }
    end
    local function list_tab(current) return current.tab == 2 or current.tab == 3 end
    local function snapshot(item) return type(item) == "table" and item.snapshot or nil end
    local function mutation(remove)
        return {
            row = snapshot, selected = true, input = not remove,
            confirm = remove and "Delete snapshot?" or nil,
            prompt = "Snapshot name: ", default = function(entry) return entry.name or "" end,
            accept = function(name) return remove or name ~= "" end,
            run = function(entry, _, _, name)
                local ok, err
                if remove then ok, err = history.delete(entry) else ok, err = history.rename(entry, name) end
                if not ok then vim.notify(err, vim.log.levels.ERROR) end
            end, refresh = true,
        }
    end
    return require("core.ui").report({
        title = "Project Statistics", filetype = "project-statistics", state = state,
        header = header,
        tabs = {
            { label = "Overview", components = overview, footer = "Tab Switch · r Refresh · S Save · c Compare · e Export · C Settings · q Close" },
            { label = "Packages", components = packages, footer = "Tab Switch · Enter Expand · o Source · s Sort · d Direction · f Filter · r Refresh · q Close" },
            { label = "Files", components = files, footer = "Tab Switch · Enter Expand · o Source · s Sort · d Direction · f Filter · r Refresh · q Close" },
            { label = "History", components = history_view, footer = "Tab Switch · Enter Open · S Save · c Compare · R Rename · D Delete · q Close" },
        },
        commands = {
            s = { field = "sort", choices = { "name", "code", "lines", "comments", "complexity", "size" }, labels = sort_labels, prompt = "Sort by" },
            d = { field = "descending", toggle = true, when = list_tab },
            f = { field = "filter", prompt = "Filter: " },
            r = { load = function(current, done) callbacks.refresh(current.result.root, done) end },
            S = { run = function(_, current, screen) callbacks.save(current.result, screen:completion()) end },
            c = { run = function(_, current) callbacks.compare(current.result.root) end },
            e = { run = function(_, current) callbacks.export(current.result) end },
            C = { run = function() callbacks.configure() end },
            D = mutation(true), R = mutation(false),
        },
    })
end

return M
