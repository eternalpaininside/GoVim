local M = {}

local ui = require("go_tools.duplicates.ui")
local groups_view = require(
	"go_tools.duplicates.ui.groups"
)
local files_view = require(
	"go_tools.duplicates.ui.files"
)
local packages_view = require(
	"go_tools.duplicates.ui.packages"
)
local history_view = require(
	"go_tools.duplicates.ui.history"
)
local comparison_view = require(
	"go_tools.duplicates.ui.comparison"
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

-- Public presenter API retained for callers that build their own documents.
M.overview = require("go_tools.duplicates.ui.overview").render

local tab_modules = { groups = groups_view, files = files_view, packages = packages_view, history = history_view }

function M.build_document(result, tab, width, state)
    local document = ui.new(width)
    header(document, result, tab)
    if tab == "overview" then M.overview(document, result)
    elseif tab_modules[tab] then tab_modules[tab].render(document, result, state and state[tab])
    else
        ui.heading(document, ui.tabs[ui.tab_index(tab)].label)
        ui.empty(document, "This tab is not implemented yet")
    end
    return document
end

local function occurrence_location(occurrence, state)
    if not occurrence then return end
    local path = occurrence.path or vim.fs.joinpath(state.result.root, occurrence.relative_path)
    return { path = path, row = occurrence.row, col = occurrence.col, zero_based = true,
        reveal = false, error = "Source file not found: " .. path }
end

local function source(action, state)
    if not action then return end
    if action.kind == "occurrence" then return occurrence_location(action.occurrence, state) end
    if action.kind == "group" then return occurrence_location(action.group.occurrences[1], state) end
    local file = action.file
    if action.kind == "package" then
        local index = packages_view.index_files(state.result.statistics.files)
        file = files_view.select(index[action.package.name] or {}, files_view.new_state())[1]
    end
    if not file then return end
    local entries = files_view.index_occurrences(state.result.groups)[file.path] or {}
    return occurrence_location(entries[1] and entries[1].occurrence or {
        path = file.path, relative_path = file.relative_path, row = 0, col = 0,
    }, state)
end

function M.open(result, callbacks, initial_tab)
    assert(type(result) == "table" and type(result.root) == "string" and type(result.statistics) == "table")
    callbacks = callbacks or {}
    local state = { result = result, tab = initial_tab or "overview", refreshing = false,
        groups = groups_view.new_state(), files = files_view.new_state(),
        packages = packages_view.new_state(), history = history_view.new_state() }
    local function snapshot(item) return item and item.kind == "snapshot" and item.entry or nil end
    local function history_operation(name)
        return { selected = true, row = snapshot, run = function(entry, current, screen)
            history_view[name](current.history, entry, screen:completion("history"))
        end }
    end
    local function content(tab)
        return function(current, screen)
            if tab == "overview" then return require("go_tools.duplicates.ui.overview").components(current.result, screen.window:size().width - 2) end
            local provider = tab_modules[tab]
            if provider.components then return provider.components(current.result, current[tab]) end
            return { { type = "custom", render = function(document) provider.render(document, current.result, current[tab]) end } }
        end
    end
    local panes = {}
    for index, tab in ipairs(ui.tabs) do
        local id = tab.id
        panes[index] = { id = id, label = tab.label, components = content(id),
            footer = (id == "groups" or id == "files" or id == "packages")
                and "Enter Expand · o Source · f Filter · / Search · s Sort · d Direction · zR Expand all · zM Collapse all · q Close"
                or "Tab Switch · Enter Open · c Compare ·  r Refresh · q Close" }
        if tab_modules[id] then
            panes[index].list = { state = id, provider = tab_modules[id],
                rows = function(current)
                    return id == "groups" and current.result.groups or id == "history" and current.history.entries or current.result.statistics[id]
                end,
                index = id == "packages" and function(current) return packages_view.index_files(current.result.statistics.files) end or nil,
                id = id == "groups" and ui.group_id or id == "files" and files_view.file_id or id == "packages" and packages_view.package_id or history_view.snapshot_id,
                sort_labels = id == "groups" and { size = "Fragment size", occurrences = "Occurrence count", similarity = "Average similarity", type = "Duplicate type" } or nil,
            }
        end
    end
    panes[5].footer = "Enter Expand · S Save · c Compare · R Rename · D Delete · e Export · / Search · s Sort · r Reload · q Close"
    panes[5].commands = {
        r = { refresh = true, run = function() history_view.reload(state.history, state.result.root) end },
        S = { when = function() return not state.refreshing end, run = function(_, current, screen)
            history_view.save(current.history, current.result, screen:completion("history"))
        end },
        R = history_operation("rename"), D = history_operation("delete"),
        e = { row = snapshot, selected = true, run = function(entry) history_view.export(state.history, entry) end },
        c = { row = snapshot, selected = true, run = function(entry) history_view.compare(state.history, entry) end },
    }
    return require("core.ui").collection({
        title = " Duplicate Detection ", filetype = "go_duplicates", state = state,
        busy_footer = "Analyzing project...", tabs = panes, tab_style = { numbered = true, wrap = true, padding = "", gap = "" }, legacy_controller = true,
        header = function(current) return {
            { type = "segments", items = { { "  Project: ", "muted" }, { project_name(current.result.root), "blue" } } },
            { type = "segments", visible = current.result.timestamp ~= nil,
                items = { { "  Analyzed: ", "muted" }, { os.date("%d.%m.%Y %H:%M:%S", current.result.timestamp or 0), "text" } } },
        } end,
        footer = function(current) return current.refreshing and "Analyzing project..." or "" end,
        filter_labels = { all = "All", affected = "Affected", clean = "Clean", exact = "Exact", structural = "Structural", similar = "Similar" },
        routes = {
            group = { tab = "groups", row = function(item) return item.group end },
            file = { tab = "files", row = function(item) return item.file end },
            package = { tab = "packages", row = function(item) return item.package end },
            snapshot = { tab = "history", row = function(item) return item.entry end },
            occurrence = { source = function(item, current) return occurrence_location(item.occurrence, current) end },
        },
        commands = {
            o = { when = function(current) return tab_modules[current.tab] ~= nil end, source = source },
            r = { when = function()
                if callbacks.refresh then return true end
                vim.notify("Refresh callback is not configured", vim.log.levels.INFO)
                return false
            end, error = "Analysis failed", load = function(current, done) callbacks.refresh(current.result.root, done) end,
                loaded = function(updated) history_view.reload(state.history, updated.root) end },
            c = { selected = true, run = function(item, current, screen)
                local group = item.group
                if not group then return end
                comparison_view.compare(current.result.root, group, item.occurrence, {
                    open_source = function(occurrence) require("core.ui.source").open(occurrence_location(occurrence, current), screen) end,
                })
            end },
        },
    })
end

return M
