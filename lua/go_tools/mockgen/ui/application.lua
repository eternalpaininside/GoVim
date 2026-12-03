local M = {}

local ui = require("core.ui_v2")
local interfaces = require("go_tools.mockgen.interfaces")
local generator = require("go_tools.mockgen.generator")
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

		loading = false,
		error = nil,
		request = 0,

		generation = options.generation,
		generation_revision = 0,
		generation_error = nil,
		generation_selection = nil,

		execution = {
			status = "idle",
			options = nil,
			destination = nil,
			error = nil,
			started_at = nil,
			finished_at = nil,
		},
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

		state.generation = generator.create_options(selected)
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

		local selected = interfaces_tab.selected(state)
		local first = selected[1]

		if not interfaces_tab.is_available(state, entry) then
			return false
		end

		state.selected[id] = true

		return true
	end

	callbacks.select_package = function(entry)
		if not entry then
			return false
		end

		state.selected = {}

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

	callbacks.generate = function(options)
		if state.execution.status == "running" then
			return false
		end

		state.generation_error = nil

		local run = {
			status = "running",
			options = vim.deepcopy(options),
			destination = nil,
			error = nil,
			started_at = vim.uv.hrtime(),
			finished_at = nil,
		}

		state.execution = run

		application:switch("execution")
		application:render()

		generator.generate(run.options, function(destination, err)
			run.finished_at = vim.uv.hrtime()

			if destination then
				run.status = "completed"
				run.destination = destination
			else
				run.status = "failed"
				run.error = err
			end

			if application:valid() then
				application:render()
			end
		end)

		return false
	end

	callbacks.regenerate = function()
		local run = state.execution

		if run.status == "running" or not run.options then
			return false
		end

		return callbacks.generate(run.options)
	end

	callbacks.open_generated = function()
		local destination = state.execution.destination

		if not destination then
			return false
		end

		application:close()

		if state.source_win
			and vim.api.nvim_win_is_valid(state.source_win)
		then
			vim.api.nvim_set_current_win(state.source_win)
		end

		vim.cmd.edit(vim.fn.fnameescape(destination))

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
