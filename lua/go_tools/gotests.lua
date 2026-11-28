local M = {}

local function notify(message)
	vim.notify(message, vim.log.levels.WARN)
end

local function generate(all)
	local buf = vim.api.nvim_get_current_buf()
	local file = vim.api.nvim_buf_get_name(buf)

	if vim.bo[buf].filetype ~= "go" then
		return
	end

	if file:match("_test%.go$") then
		notify("Cannot generate tests from a test file")
		return
	end

	if vim.fn.executable("gotests") ~= 1 then
		notify("gotests executable not found")
		return
	end

	vim.cmd("silent update")

	local args = { "gotests", "-w" }
	local test_name = nil

	if all then
		table.insert(args, "-all")
	else
		local node = vim.treesitter.get_node()

		while node
			and node:type() ~= "function_declaration"
			and node:type() ~= "method_declaration" do
			node = node:parent()
		end

		if not node then
			notify("Place cursor inside a function or method")
			return
		end

		local name_node = node:field("name")[1]

		if not name_node then
			return
		end

		local name = vim.treesitter.get_node_text(
			name_node, buf
		)

		test_name = "Test" .. name

		if node:type() == "method_declaration" then
			local receiver = node:field("receiver")[1]
			local param = receiver
				and receiver:named_child(0)

			local typ = param
				and param:field("type")[1]

			if typ then
				local receiver_name =
					vim.treesitter.get_node_text(typ, buf)

				receiver_name = receiver_name
					:gsub("^%*", "")
					:gsub("%[.*%]$", "")

				test_name = "Test" ..
					receiver_name .. "_" .. name
			end
		end

		table.insert(args, "-only")
		table.insert(args, "^" .. name .. "$")
	end

	local test_file = file:gsub("%.go$", "_test.go")

	-- Protect unsaved changes in the test file.
	local test_buf = vim.fn.bufnr(test_file)

	if test_buf ~= -1 and vim.bo[test_buf].modified then
		notify("Save the test file before generating")
		return
	end

	table.insert(args, file)

	local result = vim.system(args, {
		text = true,
		cwd = vim.fs.dirname(file),
	}):wait()

	if result.code ~= 0 then
		notify(result.stderr or "gotests failed")
		return
	end

	if vim.fn.filereadable(test_file) ~= 1 then
		notify("No test file generated")
		return
	end

	vim.cmd("edit " .. vim.fn.fnameescape(test_file))
	vim.cmd("checktime")

	if test_name then
		vim.api.nvim_win_set_cursor(0, { 1, 0 })

		vim.fn.search(
			"\\Vfunc " .. test_name .. "(",
			"cw"
		)
	end

	vim.notify("Test generation completed")
end

function M.generate()
	generate(false)
end

function M.generate_all()
	generate(true)
end

local function get_function_node()
	local node = vim.treesitter.get_node()

	while node do
		local kind = node:type()

		if kind == "function_declaration"
			or kind == "method_declaration" then
			return node
		end

		node = node:parent()
	end
end

local function get_function_name(node, buf)
	local name_node = node:field("name")[1]

	if not name_node then
		return nil
	end

	local name = vim.treesitter.get_node_text(
		name_node, buf
	)

	if node:type() == "method_declaration" then
		local receiver = node:field("receiver")[1]

		local param = receiver
			and receiver:named_child(0)

		local typ = param
			and param:field("type")[1]

		if typ then
			local receiver_name =
				vim.treesitter.get_node_text(typ, buf)

			receiver_name = receiver_name
				:gsub("^%*", "")
				:gsub("%[.*%]$", "")

			return receiver_name .. "_" .. name
		end
	end

	return name
end


local function collect_functions(directory, is_test)
	local functions = {}

	local files = vim.fn.globpath(
		directory,
		"*.go",
		false,
		true
	)

	for _, file in ipairs(files) do
		local test_file = file:match("_test%.go$") ~= nil

		if test_file == is_test then
			local buf = vim.fn.bufadd(file)

			vim.fn.bufload(buf)

			local ok, parser = pcall(
				vim.treesitter.get_parser,
				buf,
				"go"
			)

			if ok and parser then
				local root = parser:parse()[1]:root()

				for child in root:iter_children() do
					local kind = child:type()

					if kind == "function_declaration"
						or kind == "method_declaration" then
						local name = get_function_name(
							child, buf
						)

						local name_node =
							child:field("name")[1]

						if name and name_node then
							local row, col =
								name_node:start()

							table.insert(functions, {
								name = name,
								file = file,
								row = row + 1,
								col = col,
							})
						end
					end
				end
			end
		end
	end

	return functions
end

local function jump_to_function(target)
	vim.cmd(
		"edit " .. vim.fn.fnameescape(target.file)
	)

	vim.api.nvim_win_set_cursor(
		0,
		{ target.row, target.col }
	)

	vim.cmd("normal! zvzz")
end

local function select_function(targets)
	if #targets == 0 then
		notify("Corresponding function not found")
		return
	end

	if #targets == 1 then
		jump_to_function(targets[1])
		return
	end

	local items = {}

	for i, target in ipairs(targets) do
		table.insert(items, {
			idx = i,
			text = target.name .. " " .. target.file,
			file = target.file,
			pos = { target.row, target.col },
			target = target,
		})
	end

	require("snacks").picker({
		title = "Go Test / Benchmark Navigation",
		items = items,

		layout = {
			preset = "select",
		},

		format = function(item)
			return {
				{ item.target.name, "Function" },
				{ "  " },
				{
					vim.fs.basename(item.target.file),
					"Comment",
				},
			}
		end,

		confirm = function(picker, item)
			picker:close()

			if item then
				jump_to_function(item.target)
			end
		end,
	})
end

local function matches_name(name, target)
	return name == target
		or name:sub(1, #target + 1) == target .. "_"
end

function M.toggle()
	local buf = vim.api.nvim_get_current_buf()
	local file = vim.api.nvim_buf_get_name(buf)

	if vim.bo[buf].filetype ~= "go" or file == "" then
		return
	end

	local node = get_function_node()

	if not node then
		notify("Place cursor inside a function or method")
		return
	end

	local name = get_function_name(node, buf)

	if not name then
		return
	end

	vim.cmd("silent update")

	local directory = vim.fs.dirname(file)
	local is_test = file:match("_test%.go$") ~= nil

	local targets = {}

	if is_test then
		-- Test / Benchmark -> Source

		local source_name =
			name:match("^Test(.+)$")
			or name:match("^Benchmark(.+)$")

		if not source_name then
			notify("Current function is not a test or benchmark")
			return
		end

		local functions = collect_functions(
			directory, false
		)

		local best_length = 0

		for _, fn in ipairs(functions) do
			if matches_name(source_name, fn.name) then
				local length = #fn.name

				if length > best_length then
					targets = { fn }
					best_length = length
				elseif length == best_length then
					table.insert(targets, fn)
				end
			end
		end
	else
		-- Source -> Test / Benchmark

		local functions = collect_functions(
			directory, true
		)

		local test_name = "Test" .. name
		local benchmark_name = "Benchmark" .. name

		for _, fn in ipairs(functions) do
			if matches_name(fn.name, test_name)
				or matches_name(fn.name, benchmark_name) then
				table.insert(targets, fn)
			end
		end
	end

	table.sort(targets, function(a, b)
		if a.name == b.name then
			return a.file < b.file
		end

		return a.name < b.name
	end)

	select_function(targets)
end

return M
