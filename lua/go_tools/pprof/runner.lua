local execution = require("core.execution")
local config = require("go_tools.pprof.config")
local history = require("go_tools.pprof.history")

local M = {}

function M.build_args(context, settings)
	local kind = context.kind

	local args = {
		"go",
		"test",
		"-v",
		"-run=^$",
		"-bench=^" .. context.benchmark .. "$",
		"-benchtime=" .. settings.benchtime,
		"-" .. kind.flag .. "=" .. context.profile,
		"-o",
		context.binary,
	}

	local flags = {
		memprofile = "memprofilerate",
		mutexprofile = "mutexprofilefraction",
		blockprofile = "blockprofilerate",
	}

	local flag = flags[kind.flag]

	if flag then
		args[#args + 1] = "-"
			.. flag .. "=" .. tostring(settings[flag])
	end

	args[#args + 1] = "."

	return args
end

function M.analysis_args(context)
	return {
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
end

function M.new(options)
	return {
		options = vim.deepcopy(options),
		settings = config.load(),

		status = "pending",
		context = nil,

		session = nil,
		analysis = nil,

		output = nil,
		error = nil,

		saved = false,

		started_at = nil,
		finished_at = nil,
	}
end

function M.is_running(run)
	return run.status == "profiling"
		or run.status == "analyzing"
		or run.status == "stopping"
end

function M.elapsed(run)
	if not run.started_at then
		return 0
	end

	return (
		(run.finished_at or vim.uv.hrtime())
		- run.started_at
	) / 1e9
end

local function finish(run, status, err)
	run.status = status
	run.error = err
	run.finished_at = vim.uv.hrtime()

	if not run.saved and run.context then
		vim.fn.delete(run.context.directory, "rf")
	end
end

local function process_error(session)
	return session.error
		or session:get_output("stderr")
end

local function analyze(run)
	run.status = "analyzing"

	run.analysis = execution.new(
		M.analysis_args(run.context),
		{ cwd = run.context.cwd }
	)

	run.analysis:subscribe(function(session, event)
		if event ~= "finish" then
			return
		end

		if session.status == "cancelled" then
			finish(run, "cancelled")
			return
		end

		if session.status ~= "completed" then
			finish(run, "failed", process_error(session))
			return
		end

		run.output = session:get_output("stdout")

		finish(run, "completed")
	end)

	execution.start(run.analysis)
end

function M.start(run)
	if run.status ~= "pending" then
		return false
	end

	local options = run.options

	if not options.benchmark or not options.kind then
		return false, "Benchmark or profile not selected"
	end

	local directory = history.create_directory(
		options.cwd
	)

	run.context = {
		benchmark = options.benchmark,
		cwd = options.cwd,
		kind = vim.deepcopy(options.kind),

		directory = directory,
		binary = directory .. "/benchmark.test",

		profile = directory
			.. "/" .. options.kind.flag .. ".prof",
	}

	run.started_at = vim.uv.hrtime()
	run.status = "profiling"

	run.session = execution.new(
		M.build_args(run.context, run.settings),
		{ cwd = options.cwd }
	)

	run.session:subscribe(function(session, event)
		if event ~= "finish" then
			return
		end

		if session.status == "cancelled" then
			finish(run, "cancelled")
			return
		end

		if session.status ~= "completed" then
			finish(run, "failed", process_error(session))
			return
		end

		if vim.fn.filereadable(run.context.profile) ~= 1
			or vim.fn.filereadable(run.context.binary) ~= 1 then
			finish(run, "failed", "Profile or binary not generated")
			return
		end

		run.saved = history.save(run.context)

		if not run.saved then
			finish(run, "failed", "Cannot save profile")
			return
		end

		history.cleanup(
			run.context.cwd,
			run.context.directory
		)

		analyze(run)
	end)

	return execution.start(run.session)
end

function M.stop(run)
	local session

	if run.status == "profiling" then
		session = run.session
	elseif run.status == "analyzing" then
		session = run.analysis
	else
		return false
	end

	local ok, err = execution.stop(session)

	if ok then
		run.status = "stopping"
	end

	return ok, err
end

return M
