local M = {}

local function notify(message)
	vim.notify(message, vim.log.levels.WARN)
end

local function select_fields(fields, callback)
	local selected = {}

	local function step()
		local options = {
			{ action = "generate", label = "Generate constructor" },
			{ action = "all",      label = "Select all fields" },
			{ action = "none",     label = "Deselect all fields" },
		}

		for i, field in ipairs(fields) do
			table.insert(options, {
				index = i,
				label = string.format(
					"[%s] %s %s",
					selected[i] and "x" or " ",
					field.name,
					field.type
				),
			})
		end

		require("core.ui").select({ items = options, options = {
			prompt = "Constructor fields",
			format_item = function(item)
				return item.label
			end,
		}, on_select = function(item)
			if not item then
				return
			end

			if item.action == "generate" then
				local result = {}

				for i, field in ipairs(fields) do
					if selected[i] then
						table.insert(result, field)
					end
				end

				callback(result)
				return
			end

			if item.action == "all" then
				for i = 1, #fields do
					selected[i] = true
				end
			elseif item.action == "none" then
				selected = {}
			else
				selected[item.index] =
					not selected[item.index]
			end

			vim.schedule(step)
		end })
	end

	for i = 1, #fields do
		selected[i] = true
	end

	step()
end

function M.generate()
	local buf = vim.api.nvim_get_current_buf()

	if vim.bo[buf].filetype ~= "go" then
		return
	end

	vim.cmd("silent update")

	local tick = vim.api.nvim_buf_get_changedtick(buf)

	local node = vim.treesitter.get_node()

	while node and node:type() ~= "type_spec" do
		node = node:parent()
	end

	if not node then
		notify("Place cursor inside a struct")
		return
	end

	local function text(n)
		return vim.treesitter.get_node_text(n, buf)
	end

	local name_node = node:field("name")[1]
	local type_node = node:field("type")[1]

	if not name_node or not type_node
		or type_node:type() ~= "struct_type" then
		notify("Not a struct")
		return
	end

	local generic_declaration = ""
	local generic_arguments = ""
	local generic_names = {}

	local type_params = node:field("type_parameters")[1]

	if type_params then
		generic_declaration = text(type_params)

		for child in type_params:iter_children() do
			if child:type() == "type_parameter_declaration" then
				for _, param in ipairs(child:field("name")) do
					table.insert(generic_names, text(param))
				end
			end
		end

		if #generic_names == 0 then
			notify("Cannot parse generic parameters")
			return
		end

		generic_arguments = "[" ..
			table.concat(generic_names, ", ") .. "]"
	end
	local name = text(name_node)
	local constructor = "New" .. name

	local parser = vim.treesitter.get_parser(buf, "go")
	local tree = parser:parse()[1]

	-- Check existing constructor
	local function_query = vim.treesitter.query.parse(
		"go",
		[[
            (function_declaration
                name: (identifier) @name)
        ]]
	)

	for _, n in function_query:iter_captures(
		tree:root(), buf
	) do
		if text(n) == constructor then
			notify(constructor .. " already exists")
			return
		end
	end

	-- Collect struct fields
	local fields = {}

	local field_list = nil

	for child in type_node:iter_children() do
		if child:type() == "field_declaration_list" then
			field_list = child
			break
		end
	end

	if not field_list then
		notify("Cannot find struct fields")
		return
	end

	for field in field_list:iter_children() do
		if field:type() == "field_declaration" then
			local names = field:field("name")
			local typ = field:field("type")[1]

			if typ then
				local type_text = text(typ)

				if #names > 0 then
					for _, field_name in ipairs(names) do
						local field_text = text(field_name)

						if field_text ~= "_" then
							table.insert(fields, {
								name = field_text,
								type = type_text,
							})
						end
					end
				else
					-- Embedded field
					local base_type = type_text:gsub("%b[]", "")

					local field_name =
						base_type:match("([%w_]+)$")

					local raw = text(field)

					if raw:match("^%s*%*")
						and not type_text:match("^%*") then
						type_text = "*" .. type_text
					end

					if field_name then
						table.insert(fields, {
							name = field_name,
							type = type_text,
						})
					end
				end
			end
		end
	end

	local declaration = node

	while declaration:parent()
		and declaration:type() ~= "type_declaration" do
		declaration = declaration:parent()
	end

	local end_row = declaration:end_()

	select_fields(fields, function(chosen)
		require("core.ui").select({ items = {
			"Pointer (*" .. name .. generic_arguments .. ")",
			"Value (" .. name .. generic_arguments .. ")",
		}, options = {
			prompt = "Constructor return type",
		}, on_select = function(_, index)
			if not index then
				return
			end

			if not vim.api.nvim_buf_is_valid(buf)
				or vim.api.nvim_buf_get_changedtick(buf)
				~= tick then
				notify("Buffer changed. Generate again")
				return
			end

			local pointer = index == 1
			local params = {}
			local assignments = {}

			-- Keep parameter names valid and unique.
			local used = {
				[name] = true,
			}

			for _, param in ipairs(generic_names) do
				used[param] = true
			end

			local keywords = {}

			for word in (
				"break default func interface select " ..
				"case defer go map struct chan else " ..
				"goto package switch const fallthrough " ..
				"if range type continue for import " ..
				"return var"
			):gmatch("%S+") do
				keywords[word] = true
			end

			for _, field in ipairs(chosen) do
				local base = field.name:sub(1, 1):lower()
					.. field.name:sub(2)

				local param = base
				local suffix = 1

				while used[param] or keywords[param] do
					param = base .. suffix
					suffix = suffix + 1
				end

				used[param] = true

				table.insert(
					params,
					param .. " " .. field.type
				)

				table.insert(
					assignments,
					field.name .. ": " .. param
				)
			end

			local result_type =
				(pointer and "*" or "") ..
				name .. generic_arguments

			local lines = {
				"",
				"// " .. constructor ..
				" creates a new " .. name .. ".",
				"func " .. constructor .. generic_declaration .. "(",
			}

			for _, param in ipairs(params) do
				table.insert(lines, "\t" .. param .. ",")
			end

			table.insert(
				lines,
				") " .. result_type .. " {"
			)

			table.insert(
				lines,
				"\treturn " ..
				(pointer and "&" or "") ..
				name .. generic_arguments .. "{"
			)

			for _, assignment in ipairs(assignments) do
				table.insert(
					lines,
					"\t\t" .. assignment .. ","
				)
			end

			table.insert(lines, "\t}")
			table.insert(lines, "}")

			local normalized_lines = vim.split(
				table.concat(lines, "\n"),
				"\n",
				{ plain = true }
			)

			vim.api.nvim_buf_set_lines(
				buf,
				end_row + 1,
				end_row + 1,
				false,
				normalized_lines
			)

			-- Format generated code
			local ok, conform = pcall(require, "conform")

			if ok then
				conform.format({
					bufnr = buf,
					async = false,
					lsp_format = "fallback",
				})
			end

			vim.notify(
				constructor .. " generated",
				vim.log.levels.INFO
			)
		end })
	end)
end

return M
