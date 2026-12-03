local M = {}

local ui = require("core.ui_v2")
local interfaces = require("go_tools.mockgen.interfaces")
local runner = require("go_tools.mockgen.runner")
local configuration_tab = require("go_tools.mockgen.ui.configuration")
local execution_tab = require("go_tools.mockgen.ui.execution")

local interfaces_tab = require(
	"go_tools.mockgen.ui.interfaces"
)

function M.open(options)
	options = options or {}

	local application

	local state = {
		root = options.root,
		source_win = options.source_win,

		entries = {},
		selected = {},
		preview = nil,

		loading = false,
		error = nil,
		request = 0,

		generation = options.generation,
		generation_revision = 0,
		generation_error = nil,
		generation_selection = nil,

		execution = nil,
	}

	local callbacks = {}
	callbacks.sync_generation = function()
		local selected = interfaces_tab.selected(state)
		local ids = {}

		for _, entry in ipairs(selected) do
			ids[#ids + 1] = interfaces_tab.id(entry)
		end

		table.sort(ids)

		if vim.deep_equal(state.generation_selection, ids) then
			return
		end

		state.generation_selection = ids
		state.generation_revision =
			state.generation_revision + 1

		state.generation_error = nil

		if #selected == 0 then
			state.generation = nil
			return
		end

		state.generation = configuration_tab.defaults()
	end

	callbacks.scan = function()
		if state.loading then
			return false
		end

		state.request = state.request + 1

		local request = state.request

		state.loading = true
		state.error = nil

		application:render()

		interfaces.scan(state.root, function(entries, err)
			if not application:valid()
				or request ~= state.request then
				return
			end

			state.loading = false
			state.error = err

			if entries then
				state.entries = entries

				local selected = {}

				for _, entry in ipairs(entries) do
					local id = interfaces_tab.id(entry)

					if state.selected[id] then
						selected[id] = true
					end
				end

				state.selected = selected
			end

			application:render()
		end)

		return false
	end

	callbacks.toggle = function(entry)
		if not entry then
			return false
		end

		local id = interfaces_tab.id(entry)

		if state.selected[id] then
			state.selected[id] = nil
			return true
		end

		state.selected[id] = true
		return true
	end

	callbacks.select_package = function(entry)
		if not entry then
			return false
		end

		for _, item in ipairs(state.entries) do
			if item.directory == entry.directory
				and item.package == entry.package then
				state.selected[interfaces_tab.id(item)] = true
			end
		end

		return true
	end

	callbacks.clear_selection = function()
		state.selected = {}
		return true
	end

	callbacks.preview = function(entry)
		if not entry then
			return false
		end

		local id = interfaces_tab.id(entry)

		if state.preview == id then
			state.preview = nil
		else
			state.preview = id
		end

		return true
	end

	callbacks.open_source = function(entry)
		if not entry then
			return false
		end

		application:close()

		if state.source_win
			and vim.api.nvim_win_is_valid(state.source_win) then
			vim.api.nvim_set_current_win(state.source_win)
		end

		vim.cmd.edit(vim.fn.fnameescape(entry.file))

		vim.api.nvim_win_set_cursor(0, {
			entry.row + 1,
			entry.col,
		})

		return false
	end

	callbacks.configure_generation = function()
		if #interfaces_tab.selected(state) == 0 then
			return false
		end

		application:switch("configuration")

		return false
	end

	callbacks.generate = function(tasks)
		if state.execution
			and state.execution:is_running() then
			return false
		end

		state.generation_error = nil

		local run = runner.new(tasks, function()
			if application:valid() then
				application:render()
			end
		end)

		state.execution = run

		application:switch("execution")

		run:start()

		return false
	end

	callbacks.regenerate = function()
		local run = state.execution

		if not run or run:is_running() then
			return false
		end

		local tasks = {}

		for _, task in ipairs(run.tasks) do
			if task.status == "failed"
				or task.status == "skipped"
				or task.status == "pending" then
				tasks[#tasks + 1] = {
					id = task.id,
					strategy = task.strategy,
					options = vim.deepcopy(task.options),
				}
			end
		end

		if #tasks == 0 then
			return false
		end

		return callbacks.generate(tasks)
	end

	callbacks.stop_generation = function()
		local run = state.execution

		if not run then
			return false
		end

		return run:stop()
	end

	callbacks.open_generated = function(task)
		if not task or not task.destination then
			return false
		end

		application:close()

		if state.source_win
			and vim.api.nvim_win_is_valid(state.source_win)
		then
			vim.api.nvim_set_current_win(state.source_win)
		end

		vim.cmd.edit(
			vim.fn.fnameescape(task.destination)
		)

		return false
	end

	application = ui.application({
		title = "go mock generator",
		filetype = "govim-mockgen",

		width = 0.95,
		height = 0.9,

		active = "interfaces",

		actions = {
			C = {
				handler = function()
					require(
						"go_tools.mockgen.config_view"
					).open()

					return true
				end,
			},
		},

		tabs = {
			interfaces_tab.tab(state, callbacks),
			configuration_tab.tab(state, callbacks),
			execution_tab.tab(state, callbacks)
		},
	})

	callbacks.scan()

	return application
end

return M
