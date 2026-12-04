local window = require("core.ui_v2.window")
local document = require("core.ui_v2.document")
local renderer = require("core.ui_v2.renderer")
local events = require("core.ui_v2.events")
local navigation = require("core.ui_v2.navigation")

local M = {}
local Screen = {}

Screen.__index = Screen

function Screen:valid()
	return not self.closed
		and self.window ~= nil
		and self.window:valid()
end

function Screen:get(key)
	if key == nil then
		return self.state
	end

	return self.state[key]
end

function Screen:set(key, value)
	if not self:valid() then
		return
	end

	self.state[key] = value
	self:render()
end

function Screen:update(values)
	if not self:valid() then
		return
	end

	for key, value in pairs(values) do
		self.state[key] = value
	end

	self:render()
end

function Screen:component_state(id, defaults)
	assert(
		id ~= nil,
		"Component state requires an id"
	)

	if self.components_state[id] == nil then
		self.components_state[id] = vim.deepcopy(
			defaults or {}
		)
	end

	return self.components_state[id]
end

function Screen:reset_component(id)
	self.components_state[id] = nil
	self:render()
end

function Screen:selected()
	if not self:valid() or not self.document then
		return nil
	end

	local cursor = self.window:cursor()

	return self.document:get_row(cursor[1])
end

function Screen:select(id)
	if not self:valid() or not self.document then
		return false
	end

	local row = self.document:find(id)

	if not row then
		return false
	end

	self.window:set_cursor(row, 0)

	return true
end

function Screen:select_first()
	navigation.first(self)
end

function Screen:select_last()
	navigation.last(self)
end

function Screen:save_view()
	return navigation.save(self)
end

function Screen:restore_view(saved)
	navigation.restore(self, saved)
end

function Screen:switch_tab(id, target)
	if not self:valid() then
		return false
	end

	return require("core.ui_v2.components.tabs")
		.switch(self, id, target)
end

function Screen:active_tab(id)
	return require("core.ui_v2.components.tabs")
		.active(self, id)
end

function Screen:render_footer()
	local footer = self.options.footer

	if type(footer) ~= "function" then
		return
	end

	footer = footer(self.state, self)

	window.set_footer(self.window.win, footer)
end

function Screen:render()
	if not self:valid() or self.rendering then
		return
	end

	self.rendering = true

	local ok, err = xpcall(function()
		local saved

		if self.document then
			saved = navigation.save(self)
		end

		local size = self.window:size()
		local doc = document.new(size.width)

		self.tab_controllers = {}
		self.pending_layout = nil

		renderer.render(
			doc,
			self.options.components,
			self
		)

		doc:render(self.window.buf)

		self.document = doc

		self.events:sync(doc)

		navigation.restore(self, saved)

		self:render_footer()
	end, debug.traceback)

	self.rendering = false

	if not ok then
		error(err, 0)
	end

	if self:valid() then
		self:sync_layout()

		if self.layout_id and self.layout then
			self.window:set_cursor(1, 0)

			vim.api.nvim_win_call(
				self.window.win,
				function()
					vim.fn.winrestview({
						topline = 1,
						leftcol = 0,
					})
				end
			)
		end

		if self.events then
			self.events:cursor_changed()
		end
	end
end

function Screen:on(name, callback)
	return self.events:on(name, callback)
end

function Screen:emit(name, ...)
	if self.events then
		self.events:emit(name, ...)
	end
end

function Screen:sync_layout()
	local pending = self.pending_layout

	if not pending then
		if self.layout_id then
			self:unmount_layout()
		end

		return
	end

	if self.layout
		and self.layout:valid()
		and self.layout_id == pending.id then
		self.layout.options.padding =
			pending.options.padding

		self.layout:resize()

		return
	end

	self:unmount_layout()

	local layout = self:mount_layout(
		pending.options
	)

	self.layout_id = pending.id

	if layout and pending.saved then
		layout:restore(pending.saved)
	end
end

function Screen:mount_layout(options)
	if not self:valid() then
		return nil
	end

	self:unmount_layout()

	local embedded = require(
		"core.ui_v2.layout.embedded"
	)

	self.layout = embedded.open(self, options)

	self.layout_resize_subscription =
		self:on("resize", function()
			if self.layout and not self.layout_id then
				self.layout:resize()
			end
		end)

	return self.layout
end

function Screen:unmount_layout()
	if self.layout_resize_subscription then
		self.layout_resize_subscription()

		self.layout_resize_subscription = nil
	end

	local layout = self.layout

	self.layout = nil
	self.layout_id = nil

	if layout then
		layout:close()
	end
end

function Screen:panel(id)
	if not self.layout then
		return nil
	end

	return self.layout:panel(id)
end

function Screen:bind()
	navigation.bind(self.events)

	self.events:set_default("q", function(screen)
		screen:close()
	end)

	self.events:set_default("<Esc>", function(screen)
		screen:close()
	end)

	for key, callback in pairs(self.options.actions or {}) do
		self.events:set_action(key, callback)
	end
end

function Screen:focus()
	if self:valid() then
		self.window:focus()
	end
end

function Screen:cleanup()
	if self.closed then
		return
	end

	self.closed = true

	self:unmount_layout()

	if self.events then
		self.events:close()
	end

	self.document = nil
	self.events = nil

	if self.options.on_close then
		self.options.on_close(self)
	end
end

function Screen:close()
	if self.closed then
		return
	end

	self:unmount_layout()

	if self.window then
		self.window:close()
	else
		self:cleanup()
	end
end

function M.open(options)
	assert(
		type(options) == "table",
		"Screen options must be a table"
	)

	assert(
		type(options.components) == "table"
		or type(options.components) == "function",
		"Screen requires components"
	)

	options.navigation = options.navigation or "free"

	local self = setmetatable({
		options = options,

		state = vim.deepcopy(
			options.state or {}
		),

		components_state = {},

		window = nil,
		document = nil,
		events = nil,

		closed = false,
		rendering = false,
	}, Screen)

	local ok, err = xpcall(function()
		self.window = window.open({
			geometry = options.geometry,

			relative = options.relative,
			parent_win = options.parent_win,
			auto_resize = options.auto_resize,

			focusable = options.focusable,
			zindex = options.zindex,

			title = options.title or "GoVim",
			footer = type(options.footer) ~= "function"
				and options.footer
				or nil,

			width = options.width or 0.94,
			height = options.height or 0.9,

			filetype = options.filetype
				or "govim-ui-v2",

			border = options.border,
			enter = options.enter,
			restore_focus = options.restore_focus,

			on_resize = function()
				self:render()
				self:emit("resize", self)
			end,

			on_close = function()
				self:cleanup()
			end,
		})

		self.events = events.new(self)
		self.events:attach()

		self:bind()
		self:render()

		if options.on_open then
			options.on_open(self)
		end
	end, debug.traceback)

	if not ok then
		self:close()
		error(err, 0)
	end

	return self
end

return M
