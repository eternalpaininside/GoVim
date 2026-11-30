local M = {}

local editor = require("core.ui.value")

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "GoVim Form",
	})
end


local function format_value(value)
	if type(value) == "boolean" then
		return value and "ON" or "OFF"
	end

	if type(value) == "table" then
		return vim.json.encode(value)
	end

	if value == "" then
		return "None"
	end

	return tostring(value)
end

local function value_color(value)
	if type(value) == "boolean" then
		return value and "green" or "red"
	end

	if value == "" then
		return "muted"
	end

	return "title"
end

local function valid(state)
	return state.window
		and vim.api.nvim_win_is_valid(state.window.win)
		and vim.api.nvim_buf_is_valid(state.window.buf)
end

local function render(state)
    if not valid(state) then return end
    state.screen:render()
    state.screen:select("fields:" .. state.index)
end

local function move(state, direction)
	local maximum = #state.schema

	if state.on_generate then
		maximum = maximum + 1
	end

	state.index = math.max(
		1,
		math.min(maximum, state.index + direction)
	)

	render(state)
end

local function update(state, item, value)
	local validator = state.validate or editor.validate

	if not validator(item, value) then
		notify("Invalid value", vim.log.levels.WARN)
		return
	end

	if state.on_change then
		local ok, err = state.on_change(
			item.key,
			value
		)

		if not ok then
			notify(err, vim.log.levels.ERROR)
			return
		end
	end

	state.values[item.key] = vim.deepcopy(value)

	render(state)
end

local function generate(state)
	if not state.on_generate then
		return
	end

	state.on_generate(
		vim.deepcopy(state.values),
		function()
			if valid(state) then
				state.window:close()
			end
		end
	)
end

local function edit(state)
    local item = state.schema[state.index]
    if not item then generate(state); return end
    editor.edit(item, state.values[item.key], {
        form = true, alive = function() return valid(state) end,
        error = function(err) notify(err, vim.log.levels.WARN) end,
        apply = function(value) update(state, item, value) end,
    })
end
function M.open(options)

	local state = {
		title = options.title,
		header = options.header,
		schema = options.schema,
		values = vim.deepcopy(options.values),
		on_change = options.on_change,
		on_generate = options.on_generate,
		on_reset_category = options.on_reset_category,
		validate = options.validate,
		index = 1,
	}

	local screen = require("core.ui").open({
        title = state.title, filetype = options.filetype or "govim-form",
        width = options.width or 0.85, height = options.height or 0.85,
        state = state, state_reference = true, defer = true,
        components = {
            { type = "heading", text = state.title },
            { type = "lines", items = state.header, padding = "  ", color = "muted" },
            { type = "table", id = "fields", controls = false,
                row_id = "index",
                rows = function()
                    local rows = {}
                    for index, item in ipairs(state.schema) do
                        rows[#rows + 1] = { index = index, item = item }
                    end
                    if state.on_generate then
                        rows[#rows + 1] = { index = #state.schema + 1, generate = true }
                    end
                    return rows
                end,
                columns = {
                    { key = "label", label = "Option", flex = 1,
                        value = function(row) return row.generate and "Generate Mock" or row.item.label end,
                        color = function(_, row) return row.generate and "green" or "text" end },
                    { key = "value", label = "Value", flex = 1,
                        value = function(row) return row.item and state.values[row.item.key] end,
                        format = function(value, row) return row.generate and "" or row.item.format and row.item.format(value) or format_value(value) end,
                        color = function(value) return value_color(value) end },
                },
            },
        },
        footer = options.footer or state.on_generate and "Enter Edit · g Generate · q Close"
            or "Enter Edit · r Reset · R Reset all · X Reset category · q Close",
    })
    state.screen, state.window = screen, screen.window
    local function map(key, callback)
        screen.options.actions = screen.options.actions or {}
        screen.options.actions[key] = function()
            local id = screen:selected_id()
            state.index = tonumber((id or ""):match("^fields:(%d+)$")) or state.index
            callback()
        end
    end

	map("j", function()
		move(state, 1)
	end)

	map("k", function()
		move(state, -1)
	end)

	map("<Down>", function()
		move(state, 1)
	end)

	map("<Up>", function()
		move(state, -1)
	end)

	map("<CR>", function()
		edit(state)
	end)

	map("q", function()
		state.window:close()
	end)

	if state.on_generate then
		map("g", function()
			generate(state)
		end)
	end

    local function reset(callback, key)
        local values, err
        if key == nil then values, err = callback() else values, err = callback(key) end
        if not values then notify(err, vim.log.levels.ERROR); return end
        state.values = values
        render(state)
    end
    if options.on_reset_category then
        map("X", function()
            require("core.ui.actions").confirm("Reset selected category?", "Reset category", function()
                reset(options.on_reset_category)
            end)
        end)
    end
    if options.on_reset then
        map("r", function()
            local item = state.schema[state.index]
            if item then reset(options.on_reset, item.key) end
        end)
    end
    if options.on_reset_all then
        map("R", function()
            require("core.ui.actions").confirm(options.reset_prompt or "Reset " .. state.title .. "?", "Reset all settings", function()
                reset(options.on_reset_all)
            end)
        end)
    end

    if options.on_submit then
        map(options.submit_key or "s", function()
            options.on_submit(vim.deepcopy(state.values), function() screen:close() end)
        end)
    end
    for key, callback in pairs(options.actions or {}) do
        map(key, function() callback(state, screen); render(state) end)
    end
	render(state)
    return screen
end

return M
