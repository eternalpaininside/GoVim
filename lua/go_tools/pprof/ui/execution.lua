local M = {}

local format = require("go_tools.pprof.ui.format")
local runner = require("go_tools.pprof.runner")

local colors = {
	pending = "muted",
	profiling = "yellow",
	analyzing = "blue",
	stopping = "yellow",
	completed = "green",
	failed = "red",
	cancelled = "muted",
}

local function append_log(components, session, prefix)
	if not session then
		return
	end

	for _, stream in ipairs({ "stdout", "stderr" }) do
		for index, line in ipairs(
			session:get_lines(stream)
		) do
			local color = "text"

			if stream == "stderr" then
				color = "red"
			elseif line == "PASS"
				or line:match("^ok%s+") then
				color = "green"
			elseif line:match("^Benchmark") then
				color = "cyan"
			elseif line:match("^FAIL") then
				color = "red"
			end

			components[#components + 1] = {
				type = "text",
				id = prefix .. ":" .. stream .. ":" .. index,
				text = "  " .. line,
				color = color,
			}
		end
	end
end

function M.components(state)
	local run = state.run

	if not run then
		return {
			format.heading("EXECUTION INFORMATION"),
			format.metric("Status", "Pending", "muted"),

			{ type = "space" },

			{
				type = "text",
				text = "  No profiling session started.",
				color = "muted",
			},
		}
	end

	local components = {
		format.heading("EXECUTION INFORMATION"),

		format.metric(
			"Status",
			run.status,
			colors[run.status]
		),

		format.metric(
			"Benchmark",
			run.options.benchmark,
			"cyan"
		),

		format.metric(
			"Profile",
			run.options.kind.name
		),

		format.metric(
			"Directory",
			run.options.cwd
		),

		format.metric(
			"Duration",
			run.settings.benchtime
		),

		format.metric(
			"Elapsed",
			string.format("%.2fs", runner.elapsed(run))
		),

		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		format.heading("PROFILING STAGES"),
	}

	local stages = {
		{ "Run benchmark",   run.session },
		{ "Analyze profile", run.analysis },
	}

	for _, stage in ipairs(stages) do
		local status = stage[2]
			and stage[2].status or "pending"

		components[#components + 1] = format.metric(
			stage[1],
			status,
			({
				completed = "green",
				running = "yellow",
				failed = "red",
				stopping = "yellow",
			})[status] or "muted"
		)
	end

	components[#components + 1] = format.metric(
		"Profile saved",
		run.saved and "Yes" or "No",
		run.saved and "green" or "muted"
	)

	vim.list_extend(components, {
		{ type = "space" },
		{ type = "separator" },
		{ type = "space" },

		format.heading("EXECUTION LOG"),
	})

	append_log(components, run.session, "profiling")

	if run.analysis then
		vim.list_extend(components, {
			{ type = "space" },
			{ type = "separator" },
			format.heading("ANALYSIS"),
		})

		components[#components + 1] = format.metric(
			"Command",
			"go tool pprof -top"
		)

		for _, line in ipairs(
			run.analysis:get_lines("stderr")
		) do
			components[#components + 1] = {
				type = "text",
				text = "  " .. line,
				color = "yellow",
			}
		end
	end

	if run.error then
		components[#components + 1] = format.heading("ERROR")

		for _, line in ipairs(vim.split(run.error, "\n")) do
			components[#components + 1] = {
				type = "text",
				text = "  " .. line,
				color = "red",
			}
		end
	end

	return components
end

function M.tab(state, callbacks)
	return {
		id = "execution",
		label = "Execution",
		navigation = "free",

		components = function()
			return M.components(state)
		end,

		actions = {
			x = {
				handler = callbacks.stop,
			},
			r = {
				handler = callbacks.rerun,
			},
			["<CR>"] = {
				handler = callbacks.overview,
			},
		},

		footer = function()
			local footer = "Tab Switch"
			local run = state.run

			if run then
				if runner.is_running(run) then
					footer = footer .. " | x Stop"
				else
					footer = footer .. " | r Rerun"
				end

				if run.status == "completed" then
					footer = footer .. " | Enter Overview"
				end
			end

			return footer .. callbacks.footer()
		end,
	}
end

return M
