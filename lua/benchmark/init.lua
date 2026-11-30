local M = {}

local last_result_path =
    vim.fn.stdpath("data") .. "/benchmarks/last.txt"

function M.get_last_result()
    return last_result_path
end

local defaults = {
	benchtime = "1s",
	count = 1,
	cpu = "",
	benchmem = true,
}

local config_path = vim.fn.stdpath("data")
	.. "/go_benchmark.json"

local config = vim.deepcopy(defaults)

local function load_config()
	if vim.fn.filereadable(config_path) ~= 1 then
		return
	end

	local ok, data = pcall(function()
		return vim.json.decode(
			table.concat(
				vim.fn.readfile(config_path), "\n"
			)
		)
	end)

	if ok and type(data) == "table" then
		config = vim.tbl_deep_extend(
			"force", defaults, data
		)
	end
end

local function save_config()
	vim.fn.mkdir(
		vim.fs.dirname(config_path), "p"
	)

	vim.fn.writefile({
		vim.json.encode(config),
	}, config_path)
end

load_config()

local function notify(message)
	vim.notify(message, vim.log.levels.WARN)
end

local function get_function_node()
	local node = vim.treesitter.get_node()

	while node do
		if node:type() == "function_declaration"
			or node:type() == "method_declaration" then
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

	return vim.treesitter.get_node_text(
		name_node, buf
	)
end

local function get_benchmark_name(node, buf)
	local name = get_function_name(node, buf)

	if not name then
		return nil
	end

	if node:type() == "method_declaration" then
		local receiver = node:field("receiver")[1]
		local param = receiver
			and receiver:named_child(0)

		local typ = param
			and param:field("type")[1]

		if not typ then
			return nil
		end

		local receiver_name =
			vim.treesitter.get_node_text(typ, buf)

		receiver_name = receiver_name
			:gsub("^%*", "")
			:gsub("%[.*%]$", "")

		return "Benchmark" ..
			receiver_name .. "_" .. name
	end

	return "Benchmark" .. name
end

local function run(pattern)
    local buf = vim.api.nvim_get_current_buf()
    local file = vim.api.nvim_buf_get_name(buf)

    if vim.bo[buf].filetype ~= "go" then
        return
    end

    vim.cmd("silent update")

    local args = {
        "go",
        "test",
        "-v",
        "-run=^$",
        "-bench=" .. pattern,
        "-benchtime=" .. config.benchtime,
        "-count=" .. tostring(config.count),
    }

    if config.benchmem then
        table.insert(args, "-benchmem")
    end

    if config.cpu ~= "" then
        table.insert(args, "-cpu=" .. config.cpu)
    end

    table.insert(args, ".")

    vim.fn.mkdir(vim.fs.dirname(last_result_path), "p")

    local command = {}

    for _, arg in ipairs(args) do
        table.insert(command, vim.fn.shellescape(arg))
    end

    local script = table.concat({
        "set -o pipefail",

        "result=" .. vim.fn.shellescape(last_result_path),

        'tmp=$(mktemp "${result}.XXXXXX") || exit 1',

        [[trap 'rm -f "$tmp"' EXIT]],

        "printf '\\033[1;34mRunning Go benchmarks...\\033[0m\\n\\n'",

        "printf '%s\\n\\n' " ..
            vim.fn.shellescape(table.concat(args, " ")),

        table.concat(command, " ") .. ' 2>&1 | tee "$tmp"',

        "status=$?",

        'if [ "$status" -eq 0 ] && grep -q "^Benchmark.*ns/op" "$tmp"; then',

        '    mv "$tmp" "$result"',

        "    printf '\\n\\033[1;32mBenchmark results available for saving.\\033[0m\\n'",

        "else",

        "    printf '\\n\\033[1;31mNo new benchmark results saved.\\033[0m\\n'",

        "fi",

        'exit "$status"',
    }, "\n")

    Snacks.terminal.open({
        "/bin/bash",
        "-c",
        script,
    }, {
        cwd = vim.fs.dirname(file),

        auto_close = false,
        auto_insert = false,
        start_insert = false,

        win = {
            position = "bottom",
            height = 0.35,
        },
    })
end

function M.run()
	local buf = vim.api.nvim_get_current_buf()

	if vim.bo[buf].filetype ~= "go" then
		return
	end

	local node = get_function_node()

	if not node then
		notify("Place cursor inside a benchmark")
		return
	end

	local name = get_function_name(node, buf)

	if not name or not name:match("^Benchmark") then
		notify("Not a benchmark function")
		return
	end

	run("^" .. name .. "$")
end

function M.run_all()
	run(".")
end

function M.generate()
	local buf = vim.api.nvim_get_current_buf()
	local file = vim.api.nvim_buf_get_name(buf)

	if vim.bo[buf].filetype ~= "go" then
		return
	end

	if file:match("_test%.go$") then
		notify("Cannot generate from a test file")
		return
	end

	local node = get_function_node()

	if not node then
		notify("Place cursor inside a function")
		return
	end

	local name = get_function_name(node, buf)
	local benchmark_name = get_benchmark_name(node, buf)

	if not name or not benchmark_name then
		return
	end

	local parser = vim.treesitter.get_parser(buf, "go")
	local root = parser:parse()[1]:root()
	local package_name

	for child in root:iter_children() do
		if child:type() == "package_clause" then
			package_name = vim.treesitter.get_node_text(
				child:named_child(0), buf
			)
			break
		end
	end

	if not package_name then
		notify("Cannot determine package name")
		return
	end

	vim.cmd("silent update")

	local test_file = file:gsub("%.go$", "_test.go")

	vim.cmd("edit " .. vim.fn.fnameescape(test_file))

	local test_buf = vim.api.nvim_get_current_buf()

	local lines = vim.api.nvim_buf_get_lines(
		test_buf, 0, -1, false
	)

	-- Create package declaration for a new file.
	if #lines == 1 and lines[1] == "" then
		vim.api.nvim_buf_set_lines(
			test_buf, 0, -1, false, {
				"package " .. package_name,
				"",
			}
		)
	end

	-- Check whether the benchmark already exists.
	vim.api.nvim_win_set_cursor(0, { 1, 0 })

	local existing = vim.fn.search(
		"\\Vfunc " .. benchmark_name .. "(",
		"cw"
	)

	if existing > 0 then
		vim.cmd("normal! zvzz")
		vim.notify("Benchmark already exists")
		return
	end

	-- Append benchmark.
	local code = {
		"",
		"func " .. benchmark_name .. "(b *testing.B) {",
		"\tfor b.Loop() {",
		"\t\t// TODO: Call " .. name ..
		" with benchmark arguments.",
		"\t}",
		"}",
	}

	vim.api.nvim_buf_set_lines(
		test_buf, -1, -1, false, code
	)

	-- Organize imports and format.
	if vim.fn.executable("goimports") == 1 then
		local source = table.concat(
			vim.api.nvim_buf_get_lines(
				test_buf, 0, -1, false
			),
			"\n"
		) .. "\n"

		local result = vim.system({
			"goimports",
			"-srcdir",
			test_file,
		}, {
			stdin = source,
			text = true,
		}):wait()

		if result.code == 0 then
			local formatted = vim.split(
				result.stdout, "\n", { plain = true }
			)

			if formatted[#formatted] == "" then
				table.remove(formatted)
			end

			vim.api.nvim_buf_set_lines(
				test_buf, 0, -1, false, formatted
			)
		else
			notify(result.stderr or "goimports failed")
		end
	else
		notify("goimports not found; import testing manually")
	end

	-- Navigate to the generated benchmark.
	vim.api.nvim_win_set_cursor(0, { 1, 0 })

	vim.fn.search(
		"\\Vfunc " .. benchmark_name .. "(",
		"cw"
	)

	vim.cmd("normal! zvzz")

	vim.notify(benchmark_name .. " generated")
end

function M.configure()
	local draft = vim.deepcopy(config)
	local win

	local function render()
		local lines = {
			"",
			"  Benchmark time    : " .. draft.benchtime,
			"",
			"  Repeat count      : " .. draft.count,
			"",
			"  GOMAXPROCS        : " ..
			(draft.cpu == "" and "default" or draft.cpu),
			"",
			"  Memory statistics : " ..
			(draft.benchmem and "[x] Enabled" or "[ ] Disabled"),
			"",
			"  ─────────────────────────────────────",
			"  Enter: Edit     s: Save",
			"  r: Reset        q: Cancel",
			"",
		}

		vim.bo[win.buf].modifiable = true

		vim.api.nvim_buf_set_lines(
			win.buf, 0, -1, false, lines
		)

		vim.bo[win.buf].modifiable = false
	end

	local function edit()
		local row = vim.api.nvim_win_get_cursor(
			win.win
		)[1]

		if row == 2 then
			vim.ui.input({
				prompt = "Benchmark time: ",
				default = draft.benchtime,
			}, function(value)
				if value and value ~= "" then
					draft.benchtime = value
					render()
				end
			end)
		elseif row == 4 then
			vim.ui.input({
				prompt = "Repeat count: ",
				default = tostring(draft.count),
			}, function(value)
				if not value then
					return
				end

				local n = tonumber(value)

				if not n or n < 1 or n % 1 ~= 0 then
					notify("Expected a positive integer")
					return
				end

				draft.count = n
				render()
			end)
		elseif row == 6 then
			vim.ui.input({
				prompt = "CPU values: ",
				default = draft.cpu,
			}, function(value)
				if value == nil then
					return
				end

				value = value:gsub("%s+", "")

				if value ~= "" then
					for _, part in ipairs(
						vim.split(value, ",", {
							plain = true,
						})
					) do
						if not part:match("^%d+$")
							or tonumber(part) < 1 then
							notify("Invalid CPU values")
							return
						end
					end
				end

				draft.cpu = value
				render()
			end)
		elseif row == 8 then
			draft.benchmem = not draft.benchmem
			render()
		end
	end

	win = Snacks.win({
		position = "float",
		width = 48,
		height = 13,
		border = "rounded",

		title = " Benchmark Configuration ",
		title_pos = "center",

		wo = {
			number = false,
			relativenumber = false,
			cursorline = true,
			signcolumn = "no",
			foldcolumn = "0",
			wrap = false,
		},

		keys = {
			edit = {
				"<CR>",
				function()
					edit()
				end,
				desc = "Edit option",
			},

			save = {
				"s",
				function()
					config = vim.deepcopy(draft)
					save_config()
					win:close()

					vim.notify(
						"Benchmark configuration saved"
					)
				end,
				desc = "Save configuration",
			},

			reset = {
				"r",
				function()
					draft = vim.deepcopy(defaults)
					render()
				end,
				desc = "Reset defaults",
			},

			cancel = {
				"q",
				function()
					win:close()
				end,
				desc = "Cancel",
			},
		},
	})

	render()

	vim.api.nvim_win_set_cursor(
		win.win, { 2, 0 }
	)
end

return M
