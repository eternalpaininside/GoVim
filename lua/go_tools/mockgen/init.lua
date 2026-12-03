local M = {}

local interfaces = require("go_tools.mockgen.interfaces")
local generator = require("go_tools.mockgen.generator")

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, {
		title = "Mock Generator",
	})
end

local function open_file(path, source_win)
	if source_win
		and vim.api.nvim_win_is_valid(source_win) then
		vim.api.nvim_set_current_win(source_win)
	end

	vim.cmd.edit(vim.fn.fnameescape(path))
end

local function execute(options, close, source_win)
	local valid, err = generator.validate(options)

	if not valid then
		notify(err, vim.log.levels.WARN)
		return
	end

	local function start()
		close()

		notify("Generating mocks...")

		generator.generate(options, function(path, error_message)
			if not path then
				notify(
					error_message,
					vim.log.levels.ERROR
				)

				return
			end

			notify(
				"Mock generated:\n"
				.. vim.fn.fnamemodify(path, ":~")
			)

			if options.auto_open then
				open_file(path, source_win)
			end
		end)
	end

	local destination =
		generator.resolve_destination(options)

	if options.overwrite
		and vim.uv.fs_lstat(destination) then
		vim.ui.select({
			"Cancel",
			"Overwrite",
		}, {
			prompt = "Overwrite existing mock?",
		}, function(choice)
			if choice == "Overwrite" then
				start()
			end
		end)
	else
		start()
	end
end

local function open_options(options, source_win)
	return M.open()
end

local function open_entries(entries, source_win)
	if #entries == 0 then
		return
	end

	local first = entries[1]

	for _, entry in ipairs(entries) do
		if entry.directory ~= first.directory
			or entry.package ~= first.package then
			notify(
				"Select interfaces from one Go package",
				vim.log.levels.WARN
			)

			return
		end
	end

	local options = generator.create_options(entries)

	open_options(options, source_win)
end

function M.generate()
	return M.open()
end

function M.select()
	return M.open()
end

function M.regenerate()
	local source_win = vim.api.nvim_get_current_win()

	local path = vim.api.nvim_buf_get_name(0)

	if path == "" then
		notify(
			"Open a generated mock file",
			vim.log.levels.WARN
		)

		return
	end

	local metadata = generator.get_metadata(path)

	if not metadata
		or metadata.version ~= 1
		or type(metadata.options) ~= "table" then
		notify(
			"No generation metadata found for this file",
			vim.log.levels.WARN
		)

		return
	end

	local options = vim.deepcopy(metadata.options)

	options.destination = path
	options.overwrite = true

	open_options(options, source_win)
end

function M.configure()
	require("go_tools.mockgen.config_view").open()
end

function M.open()
	local path = vim.api.nvim_buf_get_name(0)

	if path == "" then
		path = vim.fn.getcwd()
	end

	local root = interfaces.get_root(path)

	if not root then
		notify(
			"Go module not found",
			vim.log.levels.WARN
		)

		return
	end

	return require(
		"go_tools.mockgen.ui.application"
	).open({
		root = root,
		source_win = vim.api.nvim_get_current_win(),
	})
end

return M
