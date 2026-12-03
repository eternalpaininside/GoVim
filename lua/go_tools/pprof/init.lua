local M = {}

local profiles = {
	{
		name = "CPU",
		description = "CPU execution time",
		flag = "cpuprofile",
		sample = "cpu",
		unit = "CPU time",
	},
	{
		name = "Heap Space",
		description = "Retained memory size",
		flag = "memprofile",
		sample = "inuse_space",
		unit = "Memory",
	},
	{
		name = "Heap Objects",
		description = "Live allocated objects",
		flag = "memprofile",
		sample = "inuse_objects",
		unit = "Objects",
	},
	{
		name = "Alloc Space",
		description = "Total allocated memory",
		flag = "memprofile",
		sample = "alloc_space",
		unit = "Memory",
	},
	{
		name = "Alloc Objects",
		description = "Total allocation count",
		flag = "memprofile",
		sample = "alloc_objects",
		unit = "Objects",
	},
	{
		name = "Mutex",
		description = "Lock contention delay",
		flag = "mutexprofile",
		sample = "delay",
		unit = "Delay",
		options = {
			"-mutexprofilefraction=1",
		},
	},
	{
		name = "Block",
		description = "Synchronization blocking time",
		flag = "blockprofile",
		sample = "delay",
		unit = "Delay",
		options = {
			"-blockprofilerate=1",
		},
	},
}

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Go Profiling",
	})
end

local function get_current_benchmark()
	local cursor = vim.api.nvim_win_get_cursor(0)

	local lines = vim.api.nvim_buf_get_lines(
		0, 0, cursor[1], false
	)

	for i = #lines, 1, -1 do
		local name = lines[i]:match(
			"^%s*func%s+([%w_]+)%s*%("
		)

		if name then
			if name:match("^Benchmark") then
				return name
			end

			return nil
		end
	end

	return nil
end

function M.analyze(context, callback)
	local args = {
		"go",
		"tool",
		"pprof",
		"-top",
		"-nodecount=0",
		"-nodefraction=0",
		"-edgefraction=0",
		"-sample_index=" .. context.kind.sample,
		context.binary,
		context.profile,
	}

	vim.system(args, {
		cwd = context.cwd,
		text = true,
	}, function(result)
		vim.schedule(function()
			if result.code ~= 0 then
				notify(
					"Analysis failed:\n"
					.. (result.stderr or ""),
					vim.log.levels.ERROR
				)

				if callback then
					callback(nil, context)
				end

				return
			end

			if callback then
				callback(result.stdout or "", context)
			else
				require("go_tools.pprof.ui.application").open(
					context.benchmark,
					result.stdout or "",
					context
				)
			end
		end)
	end)
end

local function run(benchmark, cwd, kind)
	local config = require("go_tools.pprof.config").load()

	local directory = require("go_tools.pprof.history")
		.create_directory(cwd)

	local profile = directory .. "/"
		.. kind.flag .. ".prof"

	local binary = directory .. "/benchmark.test"

	local context = {
		benchmark = benchmark,
		cwd = cwd,
		directory = directory,
		profile = profile,
		binary = binary,
		kind = kind,
	}

	local args = {
		"go",
		"test",
		"-v",
		"-run=^$",
		"-bench=^" .. benchmark .. "$",
		"-benchtime=" .. config.benchtime,
		"-" .. kind.flag .. "=" .. profile,
		"-o",
		binary,
	}

	if kind.flag == "memprofile" then
		table.insert(
			args,
			"-memprofilerate="
			.. config.memprofilerate
		)
	elseif kind.flag == "mutexprofile" then
		table.insert(
			args,
			"-mutexprofilefraction="
			.. config.mutexprofilefraction
		)
	elseif kind.flag == "blockprofile" then
		table.insert(
			args,
			"-blockprofilerate="
			.. config.blockprofilerate
		)
	end

	table.insert(args, ".")

	notify(
		"Profiling " .. benchmark
		.. " [" .. kind.name .. "]..."
	)

	vim.system(args, {
		cwd = cwd,
		text = true,
	}, function(result)
		vim.schedule(function()
			if result.code ~= 0 then
				notify(
					"Benchmark failed:\n"
					.. (result.stderr or "")
					.. (result.stdout or ""),
					vim.log.levels.ERROR
				)

				return
			end

			if vim.fn.filereadable(profile) ~= 1 then
				notify(
					"Profile was not generated",
					vim.log.levels.ERROR
				)

				return
			end

			local history = require("go_tools.pprof.history")

			if history.save(context) then
				history.cleanup(
					context.cwd,
					context.directory
				)
			end

			M.analyze(context)
		end)
	end)
end

function M.run()
	if vim.bo.filetype ~= "go" then
		notify(
			"Current file is not a Go file",
			vim.log.levels.WARN
		)

		return
	end

	local benchmark = get_current_benchmark()

	if not benchmark then
		notify(
			"Benchmark not found",
			vim.log.levels.WARN
		)

		return
	end

	local file = vim.api.nvim_buf_get_name(0)
	local cwd = vim.fs.dirname(file)

	local items = {}

	for i, kind in ipairs(profiles) do
		table.insert(items, {
			idx = i,
			text = kind.name .. " " .. kind.description,
			kind = kind,
		})
	end

	Snacks.picker({
		title = "Go Profiling",
		items = items,
		layout = {
			preset = "select",
		},
		format = function(item)
			return {
				{
					string.format("%-16s", item.kind.name),
					"Title",
				},
				{
					item.kind.description,
					"Comment",
				},
			}
		end,
		confirm = function(picker, item)
			picker:close()

			if not item then
				return
			end

			run(benchmark, cwd, item.kind)
		end,
	})
end

function M.open(tab)
    local file = vim.api.nvim_buf_get_name(0)

    local cwd = file ~= ""
        and vim.fs.dirname(file)
        or vim.fn.getcwd()

    return require(
        "go_tools.pprof.ui.application"
    ).open(nil, nil, nil, {
        cwd = cwd,
        active = tab or "overview",
    })
end

function M.configure()
    require("go_tools.pprof.config").open()
end

return M
