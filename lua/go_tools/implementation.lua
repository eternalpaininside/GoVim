local M = {}

local function notify(message)
	vim.notify(message, vim.log.levels.WARN)
end

local function organize_imports(buf)
	if vim.fn.executable("goimports") ~= 1 then
		notify("goimports executable not found")
		return false
	end

	local lines = vim.api.nvim_buf_get_lines(
		buf, 0, -1, false
	)

	local result = vim.system({
		"goimports",
		"-srcdir",
		vim.api.nvim_buf_get_name(buf),
	}, {
		stdin = table.concat(lines, "\n") .. "\n",
		text = true,
	}):wait()

	if result.code ~= 0 then
		notify(result.stderr or "goimports failed")
		return false
	end

	local formatted = vim.split(
		result.stdout,
		"\n",
		{ plain = true }
	)

	if formatted[#formatted] == "" then
		table.remove(formatted)
	end

	if not vim.deep_equal(lines, formatted) then
		vim.api.nvim_buf_set_lines(
			buf, 0, -1, false, formatted
		)
	end

	return true
end

local function collect_methods(root, source, struct_name)
	local query = vim.treesitter.query.parse("go", [[
        (method_declaration
            receiver: (parameter_list) @receiver
            name: (field_identifier) @name
        ) @method
    ]])

	local methods = {}

	for _, match in query:iter_matches(root, source) do
		local captures = {}

		for id, nodes in pairs(match) do
			captures[query.captures[id]] = nodes[1]
		end

		local receiver_node = captures.receiver
		local name_node = captures.name
		local method_node = captures.method

		if receiver_node and name_node and method_node then
			local param = receiver_node:named_child(0)
			local type_node = param
				and param:field("type")[1]

			if type_node then
				local receiver_type =
					vim.treesitter.get_node_text(
						type_node, source
					)

				receiver_type = receiver_type
					:gsub("^%*", "")
					:gsub("%[.*%]$", "")

				if receiver_type == struct_name then
					local method_name =
						vim.treesitter.get_node_text(
							name_node, source
						)

					methods[method_name] =
						vim.treesitter.get_node_text(
							method_node, source
						)
				end
			end
		end
	end

	return methods
end

local function filter_methods(buf, output, struct_name)
	local parser = vim.treesitter.get_parser(buf, "go")
	local root = parser:parse()[1]:root()

	local existing = collect_methods(
		root, buf, struct_name
	)

	local source = "package generated\n\n" .. output

	local generated_parser =
		vim.treesitter.get_string_parser(source, "go")

	local generated_root =
		generated_parser:parse()[1]:root()

	if generated_root:has_error() then
		notify("Cannot parse generated methods")
		return nil
	end

	local generated = collect_methods(
		generated_root, source, struct_name
	)

	local methods = {}
	local skipped = {}

	for name, code in pairs(generated) do
		if existing[name] then
			table.insert(skipped, name)
		else
			table.insert(methods, {
				name = name,
				code = code,
			})
		end
	end

	table.sort(methods, function(a, b)
		return a.name < b.name
	end)

	local result = {}

	for _, method in ipairs(methods) do
		table.insert(result, method.code)
	end

	if #skipped > 0 then
		table.sort(skipped)

		notify(
			"Existing methods skipped: "
			.. table.concat(skipped, ", ")
			.. ". Check signatures."
		)
	end

	return table.concat(result, "\n\n")
end

function M.generate()
	local buf = vim.api.nvim_get_current_buf()

	if vim.bo[buf].filetype ~= "go" then
		return
	end

	if vim.fn.executable("impl") ~= 1 then
		notify("impl executable not found")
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

	local name_node = node:field("name")[1]
	local type_node = node:field("type")[1]

	if not name_node or not type_node
		or type_node:type() ~= "struct_type" then
		notify("Not a struct")
		return
	end

	local name = vim.treesitter.get_node_text(
		name_node, buf
	)

	local receiver = name:sub(1, 1):lower()

	local generic_names = {}
	local type_params = node:field("type_parameters")[1]

	if type_params then
		for child in type_params:iter_children() do
			if child:type() == "type_parameter_declaration" then
				for _, param in ipairs(child:field("name")) do
					table.insert(
						generic_names,
						vim.treesitter.get_node_text(param, buf)
					)
				end
			end
		end
	end

	local receiver_name = name

	if #generic_names > 0 then
		receiver_name = name .. "[" ..
			table.concat(generic_names, ", ") .. "]"
	end

	local declaration = node

	while declaration:parent()
		and declaration:type() ~= "type_declaration" do
		declaration = declaration:parent()
	end

	local end_row = declaration:end_()

	require("go_tools.interface_picker").select(buf, function(interface)
		if not interface or interface == "" then
			return
		end

		require("core.ui").select({ items = {
			"*" .. receiver_name,
			receiver_name,
		}, options = {
			prompt = "Receiver type",
		}, on_select = function(receiver_type)
			if not receiver_type then
				return
			end

			local result = vim.system({
				"impl",
				receiver .. " " .. receiver_type,
				interface,
			}, {
				text = true,
				cwd = vim.fs.dirname(
					vim.api.nvim_buf_get_name(buf)
				),
			}):wait()

			if result.code ~= 0 then
				notify(result.stderr or "impl failed")
				return
			end

			if not vim.api.nvim_buf_is_valid(buf)
				or vim.api.nvim_buf_get_changedtick(buf)
				~= tick then
				notify("Buffer changed. Generate again")
				return
			end

			local output = vim.trim(result.stdout or "")

			if output ~= "" then
				output = filter_methods(buf, output, name)

				if output == nil then
					return
				end
			end

			if output == "" then
				notify("No methods generated")
				return
			end

			local lines = vim.split(
				"\n" .. output,
				"\n",
				{ plain = true }
			)

			vim.api.nvim_buf_set_lines(
				buf,
				end_row + 1,
				end_row + 1,
				false,
				lines
			)

			if not organize_imports(buf) then
				local ok, conform = pcall(
					require, "conform"
				)

				if ok then
					conform.format({
						bufnr = buf,
						async = false,
						lsp_format = "fallback",
					})
				end
			end

			vim.notify(
				interface .. " methods generated"
			)
		end })
	end)
end

return M
