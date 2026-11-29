local M = {}

local window = require("core.ui.window")
local view = require("core.ui.settings.view")
local navigation = require("core.ui.settings.navigation")
local editor = require("core.ui.settings.editor")

local active = nil

local MIN_WIDTH = 60
local MIN_HEIGHT = 18

-- Validation

local function validate(options)
	assert(
		type(options) == "table",
		"Settings options are required"
	)

	assert(
		type(options.title) == "string",
		"Settings title is required"
	)

	assert(
		type(options.categories) == "table"
		and #options.categories > 0,
		"Settings categories are required"
	)

	assert(
		type(options.defaults) == "table",
		"Settings defaults are required"
	)

	assert(
		type(options.adapter) == "table",
		"Settings adapter is required"
	)

	local methods = {
		"get",
		"set",
		"reset",
		"reset_category",
		"reset_all",
	}

	for _, method in ipairs(methods) do
		assert(
			type(options.adapter[method]) == "function",
			"Missing adapter method: " .. method
		)
	end

	local category_ids = {}

	for _, category in ipairs(options.categories) do
		assert(
			type(category.id) == "string",
			"Category id is required"
		)

		assert(
			not category_ids[category.id],
			"Duplicate category: " .. category.id
		)

		category_ids[category.id] = true

		assert(
			type(category.label) == "string",
			"Category label is required"
		)

		assert(
			type(category.options) == "table"
			and #category.options > 0,
			"Empty category: " .. category.id
		)

		assert(
			type(options.defaults[category.id]) == "table",
			"Missing defaults: " .. category.id
		)

		local keys = {}

		for _, item in ipairs(category.options) do
			assert(
				type(item.key) == "string",
				"Setting key is required"
			)

			assert(
				not keys[item.key],
				"Duplicate setting: " .. item.key
			)

			keys[item.key] = true

			assert(
				type(item.label) == "string",
				"Setting label is required"
			)

			assert(
				options.defaults[category.id][item.key] ~= nil,
				"Missing default: "
				.. category.id
				.. "."
				.. item.key
			)
		end
	end
end

-- Layout

local function geometry()
	return window.geometry({
		width = 0.90,
		height = 0.85,
	})
end

local function calculate_layout(width, height)
	local header_height = 3
	local footer_height = 3
	local category_header_height = 5

	local sidebar_width = math.max(
		18,
		math.min(
			26,
			math.floor(width * 0.25)
		)
	)

	local content_height = height
		- header_height
		- footer_height

	local content_width = width
		- sidebar_width
		- 1

	return {
		header = {
			row = 0,
			col = 0,
			width = width,
			height = header_height,
		},

		categories = {
			row = header_height,
			col = 0,
			width = sidebar_width,
			height = content_height,
		},

		separator = {
			row = header_height,
			col = sidebar_width,
			width = 1,
			height = content_height,
		},

		category_header = {
			row = header_height,
			col = sidebar_width + 1,
			width = content_width,
			height = category_header_height,
		},

		settings = {
			row = header_height
				+ category_header_height,

			col = sidebar_width + 1,
			width = content_width,

			height = content_height
				- category_header_height,
		},

		footer = {
			row = height - footer_height,
			col = 0,
			width = width,
			height = footer_height,
		},
	}
end

local function create_panel(parent, layout, focusable)
	return parent:child({
		row = layout.row,
		col = layout.col,

		width = layout.width,
		height = layout.height,

		focusable = focusable == true,
		enter = false,

		filetype = "govim-settings",
	})
end

local function configure_panel(panel, layout)
	panel:configure({
		row = layout.row,
		col = layout.col,

		width = layout.width,
		height = layout.height,
	})
end

-- Separator

local function render_separator(panel)
	local size = panel:size()

	if not size then
		return
	end

	local lines = {}

	for _ = 1, size.height do
		lines[#lines + 1] = "│"
	end

	panel:set_lines(lines)

	local theme = require("core.ui.theme")

	vim.wo[panel.win].winhighlight =
		"Normal:" .. theme.group("separator")
		.. ",NormalFloat:"
		.. theme.group("separator")
end

-- Lifecycle

local function is_valid(session)
	if not session
		or session.closed
		or not session.windows then
		return false
	end

	for _, panel in pairs(session.windows) do
		if not panel:valid() then
			return false
		end
	end

	return true
end

local function cleanup(session)
	if session.closed then
		return
	end

	session.closed = true

	if session.group then
		pcall(
			vim.api.nvim_del_augroup_by_id,
			session.group
		)
	end

	if active == session then
		active = nil
	end

	if session.windows
		and session.windows.parent then
		session.windows.parent:close()
	end
end

function M.close()
	if active then
		cleanup(active)
	end
end

function M.is_open()
	return is_valid(active)
end

-- Resize

local function resize(session)
	if not is_valid(session) then
		cleanup(session)
		return
	end

	local size = geometry()

	if size.width < MIN_WIDTH
		or size.height < MIN_HEIGHT then
		cleanup(session)

		vim.notify(
			"Terminal is too small for Settings UI",
			vim.log.levels.WARN
		)

		return
	end

	local windows = session.windows
	local state = session.state

	navigation.save_position(windows, state)

	windows.parent:configure({
		width = size.width,
		height = size.height,

		row = size.row,
		col = size.col,
	})

	local layout = calculate_layout(
		size.width,
		size.height
	)

	configure_panel(
		windows.header,
		layout.header
	)

	configure_panel(
		windows.categories,
		layout.categories
	)

	configure_panel(
		windows.separator,
		layout.separator
	)

	configure_panel(
		windows.category_header,
		layout.category_header
	)

	configure_panel(
		windows.settings,
		layout.settings
	)

	configure_panel(
		windows.footer,
		layout.footer
	)

	render_separator(windows.separator)

	view.render(windows, state)

	navigation.restore_position(
		windows,
		state
	)

	-- Do not steal focus from an open input
	-- or selection dialog.
end

-- Keymaps

local function bind(session)
	local windows = session.windows
	local state = session.state

	navigation.bind(windows, state)
	editor.bind(windows, state)

	for _, panel in ipairs({
		windows.parent,
		windows.categories,
		windows.settings,
	}) do
		panel:map("q", function()
			cleanup(session)
		end)

		panel:map("<Esc>", function()
			cleanup(session)
		end)
	end
end

-- Events

local function bind_events(session)
	session.group = vim.api.nvim_create_augroup(
		"GoVimUI_Settings_" .. session.windows.parent.buf,
		{ clear = true }
	)

	vim.api.nvim_create_autocmd("VimResized", {
		group = session.group,

		callback = function()
			vim.schedule(function()
				if not session.closed then
					resize(session)
				end
			end)
		end,
	})

	for _, panel in pairs(session.windows) do
		vim.api.nvim_create_autocmd("WinClosed", {
			group = session.group,

			pattern = tostring(panel.win),
			once = true,

			callback = function()
				vim.schedule(function()
					cleanup(session)
				end)
			end,
		})
	end

	-- Synchronize focus when switching windows
	-- with native Neovim commands or the mouse.
	for name, panel in pairs({
		categories = session.windows.categories,
		settings = session.windows.settings,
	}) do
		local focus = name

		vim.api.nvim_create_autocmd("WinEnter", {
			group = session.group,

			callback = function()
				if not is_valid(session) then
					return
				end

				if vim.api.nvim_get_current_win()
					~= panel.win then
					return
				end

				if session.state.focus == focus then
					return
				end

				session.state.focus = focus

				navigation.refresh(
					session.windows,
					session.state
				)
			end,
		})
	end
end

-- Public API

function M.open(options)
	validate(options)

	local values = options.adapter.get()

	assert(
		type(values) == "table",
		"Adapter must return settings"
	)

	for _, category in ipairs(options.categories) do
		assert(
			type(values[category.id]) == "table",
			"Missing values: " .. category.id
		)

		for _, item in ipairs(category.options) do
			assert(
				values[category.id][item.key] ~= nil,
				"Missing value: "
				.. category.id
				.. "."
				.. item.key
			)
		end
	end

	local size = geometry()

	if size.width < MIN_WIDTH
		or size.height < MIN_HEIGHT then
		vim.notify(
			"Terminal is too small for Settings UI",
			vim.log.levels.WARN
		)

		return nil
	end

	M.close()

	local state = {
		title = options.title,

		categories = vim.deepcopy(
			options.categories
		),

		defaults = vim.deepcopy(
			options.defaults
		),

		values = vim.deepcopy(values),

		adapter = options.adapter,
	}

	navigation.initialize(state)

	local session = {
		state = state,
		windows = {},
		closed = false,
	}

	local windows = session.windows

	local ok, err = pcall(function()
		windows.parent = window.open({
			title = " Settings ",

			width = size.width,
			height = size.height,

			row = size.row,
			col = size.col,

			focusable = false,
			enter = false,

			filetype = "govim-settings",

			on_close = function()
				cleanup(session)
			end,
		})

		local layout = calculate_layout(
			size.width,
			size.height
		)

		windows.header = create_panel(
			windows.parent,
			layout.header,
			false
		)

		windows.categories = create_panel(
			windows.parent,
			layout.categories,
			true
		)

		windows.separator = create_panel(
			windows.parent,
			layout.separator,
			false
		)

		windows.category_header = create_panel(
			windows.parent,
			layout.category_header,
			false
		)

		windows.settings = create_panel(
			windows.parent,
			layout.settings,
			true
		)

		windows.footer = create_panel(
			windows.parent,
			layout.footer,
			false
		)

		render_separator(windows.separator)

		view.render(windows, state)

		bind(session)
		bind_events(session)

		active = session

		navigation.focus(windows, state)
	end)

	if not ok then
		cleanup(session)
		error(err)
	end

	return session
end

function M.refresh()
	if not M.is_open() then
		return
	end

	active.state.values = vim.deepcopy(
		active.state.adapter.get()
	)

	navigation.refresh(
		active.windows,
		active.state
	)
end

return M
