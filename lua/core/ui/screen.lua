local window = require("core.ui.window")
local functional = require("core.ui.functional")
local renderer = require("core.ui.renderer")

local M = {}
local Screen = {}

Screen.__index = Screen

function Screen:valid()
	return not self.closed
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

function Screen:selected_id()
	return functional.selected(
		self.window,
		self.document,
		"ids"
	)
end

function Screen:selected_action()
	return functional.selected(
		self.window,
		self.document,
		"actions"
	)
end

function Screen:activate()
	local action = self:selected_action()

	if type(action) == "function" then
		action(self)
    elseif type(action) == "table" then
        local callback = action.expand or action.jump or action.activate
        if callback then callback(self)
        elseif self.command then
            local line = vim.api.nvim_win_get_cursor(self.window.win)[1]
            local component = (self.document.row_tables or {})[line]
            if component and type(component.on_select) == "table" then
                self:command(vim.tbl_extend("force", { raw = true }, component.on_select))
            end
        end
	end
end

function Screen:choose(field, modes, after, table_id)
    vim.ui.select(modes, {
        prompt = "Select " .. field,
        format_item = function(item)
            return (item.label or item.name or tostring(item.value))
                .. (self.state[field] == item.value and " (active)" or "")
        end,
    }, function(item)
        if not item or not self:valid() then return end
        self.state[field] = item.value
        if after then after(self) end
        self:render()
        if table_id then require("core.ui.components.table").select_first({ id = table_id }, self) end
    end)
end

function Screen:select(id)
	for row, value in pairs((self.document or {}).ids or {}) do
		if value == id then
			vim.api.nvim_win_set_cursor(self.window.win, { row, 0 })
			return
		end
	end
end

function Screen:render(selected_id)
	if not self:valid() then
		return
	end

	local selected = selected_id or self:selected_id()
	local size = self.window:size()

	local document = functional.new(
		math.max(1, size.width - 2)
	)

	renderer.render(
		document,
		self.options.components,
		self
	)

	self.document = document
	self.state.document = document
	self:bind()

	functional.render(
		self.window,
		document,
		selected
	)
	if self.options.footer then
		local footer = self.options.footer
		if type(footer) == "function" then footer = footer(self.state, self) end
		functional.footer(self.window, footer or "")
	end
	if self.options.after_render then self.options.after_render(self) end
end

function Screen:map(key, callback)
    if not self.binding then
        self.manual_actions = self.manual_actions or {}
        self.manual_actions[key] = callback
    end
	self.bound_keys = self.bound_keys or {}
	self.bound_keys[key] = true
	self.window:map(key, function()
		if self:valid() then
			callback(self)
		end
	end)
end

function Screen:bind()
    self.binding = true
	for key in pairs(self.bound_keys or {}) do
		pcall(vim.keymap.del, "n", key, { buffer = self.window.buf })
	end
	self.bound_keys = {}
	self:map("q", function(screen)
		screen:close()
	end)

	self:map("<Esc>", function(screen)
		screen:close()
	end)

	self:map("<CR>", function(screen)
		screen:activate()
	end)
	if self.options.tabs then
        functional.bind_tabs(function(key, callback) self:map(key, callback) end,
            self.options.tabs, function() return self.state[self.options.tab_key or "tab"] end,
            function(tab)
                if self.options.on_tab then self.options.on_tab(tab, self)
                else self:set(self.options.tab_key or "tab", tab) end
            end)
    end
	renderer.bind(self.options.components, self)

	for key, callback in pairs(
		self.options.actions or {}
	) do
		self:map(key, callback)
	end
    for key, callback in pairs(self.manual_actions or {}) do self:map(key, callback) end
    self.binding = false
end

function Screen:close()
	if self.closed then
		return
	end

	self.window:close()
end

function M.open(options)
	assert(type(options) == "table")
	assert(type(options.components) == "table"
		or type(options.components) == "function")

	functional.setup()

	local self = setmetatable({
		options = options,
		state = options.state_reference and options.state or vim.deepcopy(options.state or {}),
		document = nil,
		closed = false,
	}, Screen)

	self.window = window.open({
		title = options.title or "GoVim",
		filetype = options.filetype or "govim-ui",
		width = options.width or 0.94,
		height = options.height or 0.90,
		border = options.border or "rounded",

		on_close = function()
			self.closed = true

			if options.on_close then
				options.on_close(self)
			end
		end,
	})
	vim.wo[self.window.win].cursorline = true

	local ok, err = pcall(function()
		vim.api.nvim_create_autocmd({ "VimResized", "WinResized" }, {
			group = self.window.group,
			callback = function()
				vim.schedule(function()
					if not self:valid() then return end
					local geometry = window.geometry({ width = options.width or 0.94, height = options.height or 0.90 })
					self.window:configure(geometry)
					self:render()
				end)
			end,
		})
		if not options.defer then self:render() end
	end)

	if not ok then
		self:close()
		error(err)
	end

	return self
end

return M
