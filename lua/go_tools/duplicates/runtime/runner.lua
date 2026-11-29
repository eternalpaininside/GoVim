local M = {}

local worker
local pending

local sequence = 0

local notification_id = "go_duplicates_analysis"

local function notify(message, level, options)
    options = options or {}
    options.title = "Duplicate Detection"

    Snacks.notifier.notify(
        tostring(message),
        level or vim.log.levels.INFO,
        options
    )
end

local function update_notification(task, stage)
	local elapsed = (
		vim.uv.hrtime() - task.started
	) / 1000000000

	notify(
		string.format(
			"%s\n%s\nElapsed: %.1fs",
			vim.fs.basename(task.root),
			stage,
			elapsed
		),
		vim.log.levels.INFO,
		{
			id = notification_id,
			timeout = 2500,
		}
	)
end

local function stop_timer(task)
	if not task or not task.timer then
		return
	end

	task.timer:stop()

	if not task.timer:is_closing() then
		task.timer:close()
	end

	task.timer = nil
end

local function finish(result, err)
	local task = pending

	if not task then
		return
	end

	pending = nil

	stop_timer(task)

	if result then
		notify(
			string.format(
				"Analyzed %d files in %.2fs\n"
				.. "Found %d duplicate groups",
				result.statistics.total_files,
				result.duration_ms / 1000,
				result.statistics.group_count
			),
			vim.log.levels.INFO,
			{
				id = notification_id,
				timeout = 5000,
			}
		)
	else
		notify(
			err or "Analysis failed",
			vim.log.levels.ERROR,
			{
				id = notification_id,
				timeout = 5000,
			}
		)
	end

	if task.complete then
		local ok, callback_error = pcall(
			task.complete,
			result,
			err
		)

		if not ok then
			notify(
				callback_error,
				vim.log.levels.ERROR
			)
		end
	end
end

local function start_worker()
	if worker then
		return worker
	end

	local runtimepath =
		vim.api.nvim_list_runtime_paths()

	local stderr = {}

	local job = vim.fn.jobstart({
		vim.v.progpath,
		"--headless",
		"--embed",
		"-u",
		"NONE",
		"-i",
		"NONE",
		"-n",
	}, {
		rpc = true,

		on_stderr = function(_, data)
			for _, line in ipairs(data or {}) do
				if line ~= "" then
					table.insert(stderr, line)
				end
			end

			while #stderr > 30 do
				table.remove(stderr, 1)
			end
		end,

		on_exit = function(id, code)
			vim.schedule(function()
				if worker ~= id then
					return
				end

				worker = nil

				if pending then
					local message = string.format(
						"Worker exited with code %d",
						code
					)

					if #stderr > 0 then
						message = message
							.. "\n"
							.. table.concat(stderr, "\n")
					end

					finish(nil, message)
				end
			end)
		end,
	})

	if job <= 0 then
		return nil, "Cannot start analysis worker"
	end

	worker = job

	local ok, err = pcall(
		vim.rpcrequest,
		job,
		"nvim_exec_lua",
		[[
            local runtimepath = ...

            vim.opt.runtimepath = runtimepath

            require("go_tools.duplicates.runtime.worker")
                .setup(1)

            return true
        ]],
		{ runtimepath }
	)

	if not ok then
		worker = nil

		pcall(vim.fn.jobstop, job)

		return nil, tostring(err)
	end

	return job
end

function M.on_event(event, id, payload)
	vim.schedule(function()
		if event == "notification" then
			notify(
				payload.message,
				payload.level
			)

			return
		end

		if not pending or pending.id ~= id then
			return
		end

		if event == "progress" then
			pending.stage = payload

			update_notification(
				pending,
				pending.stage
			)
		elseif event == "result" then
			finish(payload)
		elseif event == "error" then
			finish(nil, payload)
		end
	end)
end

function M.run(root, complete)
	if pending then
		return nil, "Analysis is already running"
	end

	local job, err = start_worker()

	if not job then
		return nil, err
	end

	sequence = sequence + 1

	local task = {
		id = sequence,
		root = root,
		complete = complete,

		started = vim.uv.hrtime(),
		stage = "Starting analysis",

		timer = vim.uv.new_timer(),
	}

	pending = task

	update_notification(
		task,
		task.stage
	)

	task.timer:start(
		1000,
		1000,
		vim.schedule_wrap(function()
			if pending ~= task then
				return
			end

			update_notification(
				task,
				task.stage
			)
		end)
	)

	local ok, sent = pcall(
		vim.rpcnotify,
		job,
		"nvim_exec_lua",
		[[
            require("go_tools.duplicates.runtime.worker")
                .analyze(...)
        ]],
		{
			task.id,
			root,
		}
	)

	if not ok or sent == false then
		finish(
			nil,
			"Cannot send analysis request: "
			.. tostring(sent)
		)
	end

	return true
end

function M.is_running()
	return pending ~= nil
end

function M.cancel()
	if not pending then
		return false
	end

	local task = pending
	local job = worker

	pending = nil
	worker = nil

	stop_timer(task)

	if job then
		pcall(vim.fn.jobstop, job)
	end

	notify(
		"Analysis cancelled",
		vim.log.levels.WARN,
		{
			id = notification_id,
			timeout = 3000,
		}
	)

	if task.complete then
		local ok, err = pcall(
			task.complete,
			nil,
			"Analysis cancelled"
		)

		if not ok then
			notify(err, vim.log.levels.ERROR)
		end
	end

	return true
end

function M.clear_cache(root)
	if pending then
		return nil, "Analysis is running"
	end

	if not worker then
		return true
	end

	local ok, sent = pcall(
		vim.rpcnotify,
		worker,
		"nvim_exec_lua",
		[[
            require("go_tools.duplicates.runtime.worker")
                .clear_cache(...)
        ]],
		{ root }
	)

	if not ok or sent == false then
		return nil, "Cannot clear worker cache"
	end

	return true
end

function M.shutdown()
	local task = pending
	local job = worker

	pending = nil
	worker = nil

	stop_timer(task)

	if job then
		pcall(vim.fn.jobstop, job)
	end
end

vim.api.nvim_create_autocmd("VimLeavePre", {
	group = vim.api.nvim_create_augroup(
		"DuplicateDetectionWorker",
		{ clear = true }
	),

	callback = M.shutdown,
})

return M
