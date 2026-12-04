local screen_engine = require("core.ui_v2.screen")
local geometry = require("core.ui_v2.layout.geometry")
local theme = require("core.ui_v2.theme")

local M = {}

local Layout = {}
Layout.__index = Layout

function Layout:valid()
	return not self.closed
		and self.parent:valid()
end

function Layout:geometry(index)
	local size = self.parent.window:size()

	local area = geometry.inset({
		row = 0,
		col = 0,

		width = size.width,
		height = size.height,
	}, self.options.padding)

	local panels, err = geometry.split(
		area,
		self.options
	)

	assert(panels, err)

	return panels[index]
end

function Layout:panel(id)
	return self.panels[id]
end

function Layout:active_panel()
	local current = vim.api.nvim_get_current_win()

	for id, panel in pairs(self.panels) do
		if panel:valid()
			and panel.window.win == current then
			return id, panel
		end
	end

	return self.active, self.panels[self.active]
end

function Layout:update_focus()
	local current = vim.api.nvim_get_current_win()

	for id, panel in pairs(self.panels) do
		if panel:valid() then
			local win = panel.window.win
			local focused = win == current

			vim.wo[win].cursorline = focused

			if focused then
				self.active = id
			end
		end
	end
end

function Layout:focus(id)
	if not self:valid() then
		return false
	end

	local panel = self:panel(id)

	if not panel or not panel:valid() then
		return false
	end

	self.active = id

	panel:focus()
	self:update_focus()

	return true
end

function Layout:render(id)
	if not self:valid() then
		return
	end

	if id then
		local panel = self:panel(id)

		if panel and panel:valid() then
			panel:render()
		end

		return
	end

	for _, panel in pairs(self.panels) do
		if panel:valid() then
			panel:render()
		end
	end
end

function Layout:resize()
	if not self:valid() then
		return
	end

	for _, panel in pairs(self.panels) do
		if panel:valid() then
			panel.window:resize()
			panel:render()
		end
	end
end

function Layout:save()
	local saved = {
		active = self.active,
		panels = {},
	}

	for id, panel in pairs(self.panels) do
		if panel:valid() then
			saved.panels[id] = {
				view = panel:save_view(),

				state = vim.deepcopy(
					panel.state
				),

				components_state = vim.deepcopy(
					panel.components_state
				),
			}
		end
	end

	return saved
end

function Layout:restore(saved)
	if not saved then
		return
	end

	for id, data in pairs(saved.panels or {}) do
		local panel = self:panel(id)

		if panel and panel:valid() then
			panel.state = vim.deepcopy(
				data.state or {}
			)

			panel.components_state = vim.deepcopy(
				data.components_state or {}
			)

			panel:render()
			panel:restore_view(data.view)
		end
	end

	self:focus(saved.active or self.active)

	for _, panel in pairs(self.panels) do
		if panel:valid() then
			panel.events.last_cursor = nil
			panel.events:cursor_changed()
		end
	end
end

function Layout:close()
	if self.closed then
		return
	end

	self.closed = true

	if self.augroup then
		pcall(
			vim.api.nvim_del_augroup_by_id,
			self.augroup
		)
	end

	local current = vim.api.nvim_get_current_win()
	local restore_focus = false

	for _, panel in pairs(self.panels) do
		if panel.window
			and panel.window.win == current then
			restore_focus = true
		end

		panel:close()
	end

	self.panels = {}

	if restore_focus and self.parent:valid() then
		self.parent:focus()
	end

	if self.options.on_close then
		self.options.on_close(self)
	end
end

function Layout:open_panel(child, index)
	local id = child.id

	local parent_config =
		vim.api.nvim_win_get_config(
			self.parent.window.win
		)

	local actions = vim.tbl_extend(
		"force",
		self.options.actions or {},
		child.actions or {},
		{
			["H"] = function()
				self:focus(
					self.options.children[1].id
				)
			end,

			["L"] = function()
				self:focus(
					self.options.children[2].id
				)
			end,
		}
	)

	local panel = screen_engine.open({
		title = "",
		border = "none",

		relative = "win",
		parent_win = self.parent.window.win,

		enter = false,
		restore_focus = false,

		auto_resize = false,

		zindex = (parent_config.zindex or 50) + 1,

		navigation = child.navigation or "free",
		filetype = child.filetype or "govim-panel",

		state = child.state,

		geometry = function()
			return self:geometry(index)
		end,

		components = function(state, current)
			if type(child.components) == "function" then
				return child.components(
					state,
					current,
					self
				)
			end

			return child.components
		end,

		actions = actions,

		on_close = function()
			if not self.closed then
				self.parent:close()
			end
		end,
	})

	self.panels[id] = panel

	local win = panel.window.win

	vim.wo[win].winhighlight =
		vim.wo[win].winhighlight:gsub(
			"CursorLine:[^,]+",
			"CursorLine:" .. theme.group("focused")
		)

	if child.wrap ~= nil then
		panel.window:set_wrap(child.wrap)
	end

	if child.on_cursor_change then
		panel:on("cursor_change", function(row, current)
			child.on_cursor_change(
				row,
				current,
				self
			)
		end)
	end

	return panel
end

function M.open(parent, options)
	assert(
		parent and parent:valid(),
		"Layout requires a valid parent"
	)

	assert(
		type(options.children) == "table"
		and #options.children == 2,
		"Embedded Layout requires two children"
	)

	local ids = {}

	for _, child in ipairs(options.children) do
		assert(
			type(child.id) == "string",
			"Panel requires a string id"
		)

		assert(
			not ids[child.id],
			"Duplicate panel id: " .. child.id
		)

		ids[child.id] = true
	end

	local self = setmetatable({
		parent = parent,
		options = options,

		panels = {},

		active = options.active
			or options.children[1].id,

		closed = false,
	}, Layout)

	local ok, err = xpcall(function()
		for index, child in ipairs(options.children) do
			self:open_panel(child, index)
		end

		self.augroup =
			vim.api.nvim_create_augroup(
				"GoVimV2_Embedded_"
				.. parent.window.win,
				{ clear = true }
			)

		vim.api.nvim_create_autocmd("WinEnter", {
			group = self.augroup,

			callback = function()
				if self:valid() then
					self:update_focus()
				end
			end,
		})

		self:focus(self.active)

		for _, child in ipairs(options.children) do
			local panel = self:panel(child.id)

			if panel.options.navigation == "selectable" then
				panel:select_first()
			end
		end

		for _, panel in pairs(self.panels) do
			panel.events.last_cursor = nil
			panel.events:cursor_changed()
		end
	end, debug.traceback)

	if not ok then
		self:close()
		error(err, 0)
	end

	return self
end

function M.render_separator(document, area, options)
	local panels = M.split(area, options)

	if not panels then
		return
	end

	local direction =
		options.direction or "horizontal"

	if (options.gap or 1) == 0 then
		document:space(area.height)
		return
	end

	if direction == "horizontal" then
		local column = panels[1].col
			+ panels[1].width

		for _ = 1, area.height do
			document:add(
				string.rep(" ", column) .. "│",
				{ color = "separator" }
			)
		end
	else
		local separator_row =
			panels[1].height + 1

		for row = 1, area.height do
			if row == separator_row then
				document:add(
					string.rep(" ", area.col)
					.. string.rep("─", area.width),

					{ color = "separator" }
				)
			else
				document:add("")
			end
		end
	end
end

return M
