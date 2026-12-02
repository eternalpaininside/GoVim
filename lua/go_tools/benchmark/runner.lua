local execution = require("core.execution")
local config = require("go_tools.benchmark.config")
local Parser = require("go_tools.benchmark.parser")

local M = {}

local last_result_path = vim.fs.joinpath(
	vim.fn.stdpath("data"),
	"benchmarks",
	"last.txt"
)

function M.get_last_result()
	return last_result_path
end

function M.build_args(pattern, settings)
	local args = {
		"go",
		"test",
		"-v",
		"-run=^$",
		"-bench=" .. pattern,
		"-benchtime=" .. settings.benchtime,
		"-count=" .. tostring(settings.count),
	}

	if settings.benchmem then
		args[#args + 1] = "-benchmem"
	end

	if settings.cpu ~= "" then
		args[#args + 1] = "-cpu=" .. settings.cpu
	end

	args[#args + 1] = "."

	return args
end

local function save_result(run)
	if run.session.status ~= "completed" then
		return false
	end

	if #run.parser.results == 0 then
		return false
	end

	vim.fn.mkdir(
		vim.fs.dirname(last_result_path),
		"p"
	)

	local temporary = last_result_path .. ".tmp"

	local ok, err = pcall(function()
		local result = vim.fn.writefile(
			run.session:get_lines("stdout"),
			temporary
		)

		if result ~= 0 then
			error("Cannot write benchmark results")
		end

		local renamed, rename_error =
			vim.uv.fs_rename(
				temporary,
				last_result_path
			)

		if not renamed then
			error(rename_error or "Cannot save results")
		end
	end)

	if not ok then
		vim.fn.delete(temporary)
		return false, tostring(err)
	end

	return true
end

function M.new(options)
	local settings = config.load()

	local session = execution.new(
		M.build_args(options.pattern, settings),
		{
			cwd = options.cwd,
		}
	)

	local run = {
		pattern = options.pattern,
		cwd = options.cwd,
		settings = settings,

		session = session,
		parser = Parser.new(),

		saved = false,
		save_error = nil,
	}

	session:subscribe(function(_, event, data)
		if event == "line"
			and data.stream == "stdout" then
			run.parser:parse(data.line)
		end

		if event == "finish" then
			run.saved, run.save_error =
				save_result(run)
		end

		if options.on_event then
			options.on_event(run, event, data)
		end
	end)

	return run
end

function M.start(run)
	return execution.start(run.session)
end

function M.stop(run)
	return execution.stop(run.session)
end

function M.run(options)
	local run = M.new(options)

	M.start(run)

	return run
end

return M
