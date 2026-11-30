local M = {}

function M.kind(field, value)
	if field.kind then
		return field.kind
	end

	if field.values then
		return "enum"
	end

	if type(value) == "table" and vim.islist(value) then
		return "array"
	end

	return type(value)
end

function M.format(field, value)
	if field.format then
		return tostring(field.format(value))
	end

	if value == nil then
		return "None"
	end

	if type(value) == "boolean" then
		return value and "ON" or "OFF"
	end

	if type(value) == "table" then
		if next(value) == nil then
			return "[]"
		end

		return vim.json.encode(value)
	end

	if value == "" then
		return "None"
	end

	return tostring(value)
end

function M.validate(field, value, kind)
	kind = kind or M.kind(field, value)

	if kind == "boolean" then
		if type(value) ~= "boolean" then
			return false, "Expected boolean"
		end
	elseif kind == "number" or kind == "integer" then
		if type(value) ~= "number"
			or value ~= value
			or value == math.huge
			or value == -math.huge
		then
			return false, "Expected a finite number"
		end

		if kind == "integer" and value % 1 ~= 0 then
			return false, "Expected an integer"
		end

		if field.min ~= nil and value < field.min then
			return false, "Minimum: " .. field.min
		end

		if field.max ~= nil and value > field.max then
			return false, "Maximum: " .. field.max
		end
	elseif kind == "string" then
		if type(value) ~= "string" then
			return false, "Expected string"
		end

		if field.allow_empty == false and value == "" then
			return false, "Value cannot be empty"
		end
	elseif kind == "enum" then
		if not vim.tbl_contains(field.values or {}, value) then
			return false, "Invalid option"
		end
	elseif kind == "array" then
		if type(value) ~= "table" or not vim.islist(value) then
			return false, "Expected an array"
		end

		if field.element_type then
			for _, item in ipairs(value) do
				if type(item) ~= field.element_type then
					return false,
						"Expected array of "
						.. field.element_type
				end
			end
		end
	else
		return false, "Unsupported field type: " .. kind
	end

	if field.validate then
		return field.validate(value)
	end

	return true
end

function M.parse(field, input, kind)
	if field.parse then
		return field.parse(input)
	end

	if kind == "number" or kind == "integer" then
		local value = tonumber(input)

		if value == nil then
			return nil, "Invalid number"
		end

		return value
	end

	if kind == "array" then
		local ok, value = pcall(vim.json.decode, input)

		if not ok then
			return nil, "Invalid JSON array"
		end

		return value
	end

	return input
end

function M.notify(message)
	vim.notify(
		message,
		vim.log.levels.WARN,
		{ title = "GoVim UI" }
	)
end

function M.edit(field, current, screen, callback)
	local kind = M.kind(field, current)

	local function commit(value)
		if not screen:valid() then
			return
		end

		local valid, err = M.validate(
			field,
			value,
			kind
		)

		if not valid then
			M.notify(err or "Invalid value")
			return
		end

		callback(value)
	end

	if kind == "boolean" then
		commit(not current)
		return
	end

	if kind == "enum" then
		vim.ui.select(field.values or {}, {
			prompt = field.label or field.key,

			format_item = function(value)
				local text = M.format(field, value)

				if vim.deep_equal(value, current) then
					text = text .. " (current)"
				end

				return text
			end,
		}, function(value)
			if value ~= nil then
				commit(value)
			end
		end)

		return
	end

	local default

	if field.format then
		default = tostring(field.format(current))
	elseif kind == "array" then
		default = current and next(current) ~= nil
			and vim.json.encode(current)
			or "[]"
	else
		default = current == nil
			and ""
			or tostring(current)
	end

	vim.ui.input({
		prompt = (field.label or field.key) .. ": ",
		default = default,
	}, function(input)
		if input == nil or not screen:valid() then
			return
		end

		local value, err = M.parse(
			field,
			input,
			kind
		)

		if value == nil then
			M.notify(err or "Invalid input")
			return
		end

		commit(value)
	end)
end

function M.confirm(screen, prompt, callback)
	vim.ui.select({ "Cancel", "Confirm" }, {
		prompt = prompt,
	}, function(choice)
		if choice == "Confirm" and screen:valid() then
			callback()
		end
	end)
end

return M
