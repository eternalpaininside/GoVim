local M = {}

local screen = require("core.ui_v2.screen")
local window = require("core.ui_v2.window")
local theme = require("core.ui_v2.theme")

local Split = {}
Split.__index = Split

function Split:valid()
	return not self.closed
		and self.frame ~= nil
		and self.frame:valid()
end

function Split:geometry(index)
	local geometry = window.geometry({
		width = self.options.width or 0.94,
		height = self.options.height or 0.90,
	})

	local available = math.max(
		2,
		geometry.width - 1
	)

	local left_width = math.floor(
		available * (self.options.ratio or 0.25)
	)

	left_width = math.max(
		1,
		math.min(
			available - 1,
			left_width
		)
	)

	local right_width = available - left_width

	if index == 1 then
		return {
			row = geometry.row + 1,
			col = geometry.col + 1,

			width = left_width,
			height = geometry.height,
		}
	end

	return {
		row = geometry.row + 1,
		col = geometry.col + left_width + 2,

		width = right_width,
		height = geometry.height,
	}
end

function Split:panel(index)
	return self.panels[index]
end

function Split:focus(index)
	if not self:valid() then
		return
	end

	local panel = self.panels[index]

	if not panel or not panel:valid() then
		return
	end

	self.active = index

	panel:focus()

	local selected = panel:selected()

	if panel.options.navigation == "selectable" then
		if not selected or not selected.selectable then
			panel:select_first()
		end
	end

	self:update_focus()
end

function Split:toggle_focus()
	local current = vim.api.nvim_get_current_win()

	for index, panel in ipairs(self.panels) do
		if panel.window.win == current then
			self.active = index
			break
		end
	end

	self:focus(self.active == 1 and 2 or 1)
end

function Split:render()
	if not self:valid() then
		return
	end

	for _, panel in ipairs(self.panels) do
		if panel:valid() then
			panel:render()
		end
	end
end

function Split:close()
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

	for _, panel in ipairs(self.panels) do
		panel:close()
	end

	if self.frame then
		self.frame:close()
	end

	window.restore_footer(self.parent_footer)
	self.parent_footer = nil

	if vim.api.nvim_win_is_valid(self.previous_win) then
		vim.api.nvim_set_current_win(self.previous_win)
	end

	if self.options.on_close then
		self.options.on_close(self)
	end
end

function Split:render_frame()
	if not self:valid() then
		return
	end

	local size = self.frame:size()
	local available = math.max(2, size.width - 1)

	local left_width = math.max(
		1,
		math.min(
			available - 1,
			math.floor(
				available * (self.options.ratio or 0.25)
			)
		)
	)

	local separator = string.rep(
		" ",
		left_width
	) .. "│"
	local lines = {}

	for _ = 1, size.height do
		lines[#lines + 1] = separator
	end

	local buf = self.frame.buf

	vim.bo[buf].modifiable = true

	vim.api.nvim_buf_set_lines(
		buf,
		0,
		-1,
		false,
		lines
	)

	vim.bo[buf].modifiable = false
end

function M.open(options)
	assert(
		type(options) == "table",
		"Split options must be a table"
	)

	assert(
		type(options.children) == "table"
		and #options.children == 2,
		"Split requires two panels"
	)

	local self = setmetatable({
		options = options,

		panels = {},
		active = 1,

		previous_win = vim.api.nvim_get_current_win(),

		closed = false,
	}, Split)

	local parent_config = vim.api.nvim_win_get_config(
		self.previous_win
	)

	local zindex = options.zindex
		or math.max(50, (parent_config.zindex or 0) + 1)

	local ok, err = xpcall(function()
		self.parent_footer = window.hide_footer(
			self.previous_win
		)

		self.frame = window.open({
			title = options.title or "GoVim",
			footer = options.footer,

			width = options.width or 0.94,
			height = options.height or 0.90,

			enter = false,
			focusable = false,
			restore_focus = false,

			zindex = zindex,

			on_resize = function()
				self:render_frame()
			end,

			on_close = function()
				self:close()
			end,
		})

		vim.wo[self.frame.win].cursorline = false

		self:render_frame()

		for index, child in ipairs(options.children) do
			local panel_index = index

			local actions = vim.tbl_extend(
				"force",
				child.actions or {},
				{
					["<Tab>"] = function()
						self:toggle_focus()
					end,

					["<S-Tab>"] = function()
						self:toggle_focus()
					end,

					q = function()
						self:close()
					end,

					["<Esc>"] = function()
						self:close()
					end,
				}
			)

			local panel = screen.open({
				geometry = function()
					return self:geometry(panel_index)
				end,

				border = "none",

				enter = false,
				restore_focus = false,

				zindex = zindex + 1,

				filetype = child.filetype
					or "govim-panel",
				navigation = child.navigation
					or "free",

				state = child.state,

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
					self:close()
				end,
			})

			self.panels[panel_index] = panel
		end

		self.augroup = vim.api.nvim_create_augroup(
			"GoVimV2_Split_" .. self.frame.win,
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

		for _, panel in ipairs(self.panels) do
			local win = panel.window.win

			vim.wo[win].winhighlight =
				vim.wo[win].winhighlight
				:gsub(
					"CursorLine:[^,]+",
					"CursorLine:" .. theme.group("focused")
				)
		end

		self:focus(options.active or 1)
	end, debug.traceback)

	if not ok then
		self:close()
		error(err, 0)
	end

	return self
end

function Split:update_focus()
	local current = vim.api.nvim_get_current_win()

	for index, panel in ipairs(self.panels) do
		if panel:valid() then
			local win = panel.window.win
			local focused = win == current

			vim.wo[win].cursorline = focused

			if focused then
				self.active = index
			end
		end
	end
end

return M
