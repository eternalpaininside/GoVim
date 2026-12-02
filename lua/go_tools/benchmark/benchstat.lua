local M = {}

local storage =
	vim.fn.stdpath("data") .. "/benchmarks/history"

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Benchstat",
	})
end

local function get_project(path)
	local file = path or vim.api.nvim_buf_get_name(0)

	local root = vim.fs.root(file, {
		"go.work",
		"go.mod",
		".git",
	})

	return root or vim.fn.getcwd()
end

local function get_directory(path)
	local project = get_project(path)
	local hash = vim.fn.sha256(project)

	local directory = storage .. "/" .. hash

	vim.fn.mkdir(directory, "p")

	return directory
end

local function get_results(path)
	local directory = get_directory(path)
	local results = {}

	for name, kind in vim.fs.dir(directory) do
		if kind == "file" and name:match("%.txt$") then
			local path = directory .. "/" .. name

			table.insert(results, {
				name = name:gsub("%.txt$", ""),
				path = path,
				time = vim.fn.getftime(path),
			})
		end
	end

	table.sort(results, function(a, b)
		return a.time > b.time
	end)

	return results
end

local function select_result(title, callback, exclude)
	local items = {}

	for _, result in ipairs(get_results()) do
		if result.path ~= exclude then
			table.insert(items, {
				text = result.name,
				file = result.path,
				result = result,
			})
		end
	end

	if #items == 0 then
		notify("No saved benchmark results", vim.log.levels.WARN)
		return
	end

	Snacks.picker.pick({
		title = title,
		items = items,

		format = function(item)
			return {
				{ item.result.name, "Normal" },
				{ "  " },
				{
					os.date(
						"%d.%m.%Y %H:%M",
						item.result.time
					),
					"Comment",
				},
			}
		end,

		preview = "file",

		confirm = function(picker, item)
			picker:close()

			if item then
				callback(item.result)
			end
		end,
	})
end

function M.save()
	local source = require("go_tools.benchmark").get_last_result()

	if vim.fn.filereadable(source) ~= 1 then
		notify(
			"No completed benchmark results",
			vim.log.levels.WARN
		)
		return
	end

	local directory = get_directory()

	vim.ui.input({
		prompt = "Benchmark result name: ",
		default = os.date("%Y-%m-%d_%H-%M-%S"),
	}, function(name)
		if not name or name == "" then
			return
		end

		name = vim.trim(name)
		name = name:gsub("[/\\:%c]", "_")

		if name == "" or name == "." or name == ".." then
			notify("Invalid result name", vim.log.levels.WARN)
			return
		end

		local destination =
			directory .. "/" .. name .. ".txt"

		local function save()
			local lines = vim.fn.readfile(source)

			if vim.fn.writefile(lines, destination) ~= 0 then
				notify("Cannot save result", vim.log.levels.ERROR)
				return
			end

			notify("Saved: " .. name)
		end

		if vim.fn.filereadable(destination) == 1 then
			vim.ui.select({
				"Overwrite",
				"Cancel",
			}, {
				prompt = "Result already exists",
			}, function(choice)
				if choice == "Overwrite" then
					save()
				end
			end)

			return
		end

		save()
	end)
end

function M.compare()
	if vim.fn.executable("benchstat") ~= 1 then
		notify(
			"benchstat not found",
			vim.log.levels.ERROR
		)
		return
	end

	select_result("Select baseline", function(baseline)
		select_result("Select comparison", function(candidate)
			require("go_tools.benchmark.benchstat_view").open(
				baseline,
				candidate
			)
		end, baseline.path)
	end)
end

function M.history()
	select_result("Benchmark history", function(result)
		local lines = vim.fn.readfile(result.path)

		local win = Snacks.win({
			position = "float",
			width = 0.85,
			height = 0.75,

			border = "rounded",
			title = " " .. result.name .. " ",
			title_pos = "center",

			wo = {
				number = false,
				relativenumber = false,
				wrap = false,
				signcolumn = "no",
			},
		})

		vim.bo[win.buf].modifiable = true

		vim.api.nvim_buf_set_lines(
			win.buf,
			0,
			-1,
			false,
			lines
		)

		vim.bo[win.buf].modifiable = false
	end)
end

function M.delete()
	select_result("Delete benchmark result", function(result)
		vim.ui.select({
			"Delete",
			"Cancel",
		}, {
			prompt = "Delete " .. result.name .. "?",
		}, function(choice)
			if choice ~= "Delete" then
				return
			end

			if vim.fn.delete(result.path) == 0 then
				notify("Deleted: " .. result.name)
			else
				notify("Cannot delete result", vim.log.levels.ERROR)
			end
		end)
	end)
end

function M.list(path)
	return get_results(path)
end

function M.run(baseline, candidate, callback)
	if vim.fn.executable("benchstat") ~= 1 then
		callback(nil, "benchstat not found")
		return
	end

	local before = "Before=" .. baseline.path
	local after = "After=" .. candidate.path

	vim.system({
		"benchstat",
		"-format", "csv",
		before,
		after,
	}, {
		text = true,
	}, function(csv)
		if csv.code ~= 0 then
			vim.schedule(function()
				callback(nil, csv.stderr)
			end)
			return
		end

		vim.system({
			"benchstat",
			before,
			after,
		}, {
			text = true,
		}, function(raw)
			vim.schedule(function()
				if raw.code ~= 0 then
					callback(nil, raw.stderr)
					return
				end

				callback({
					output = raw.stdout or "",
					csv = csv.stdout or "",
					stderr = raw.stderr or "",
				})
			end)
		end)
	end)
end

return M
