local M = {}

local config = require("go_tools.mockgen.config")
local assertions = require("go_tools.mockgen.assertions")
local origin = require("go_tools.mockgen.origin")

local running = {}

local function normalize(path)
	return vim.fs.normalize(
		vim.fn.fnamemodify(path, ":p")
	)
end

local function is_absolute(path)
	return path:sub(1, 1) == "/"
end

local function identifier(value)
	return type(value) == "string"
		and value:match("^[%a_][%w_]*$") ~= nil
end

local function snake_case(value)
	value = value:gsub(
		"(%u)(%u%l)",
		"%1_%2"
	)

	value = value:gsub(
		"(%l)(%u)",
		"%1_%2"
	)

	return value:lower()
end

local function metadata_path(destination)
	return vim.fs.joinpath(
		config.get_directory(),
		"history",
		vim.fn.sha256(normalize(destination)) .. ".json"
	)
end

function M.get_metadata(destination)
	return config.read_json(
		metadata_path(destination)
	)
end

function M.create_options(entries)
	local defaults = config.get()

	local first = entries[1]

	local name = #entries == 1
		and snake_case(first.name)
		or first.package

	local destination = vim.fs.joinpath(
		defaults.directory,
		name .. defaults.suffix
	)

	local package_name = defaults.package

	if first.package == "main" then
		local directory = vim.fs.relpath(
			first.root,
			first.directory
		)

		destination = vim.fs.joinpath(
			directory or first.directory,
			name .. defaults.suffix
		)

		package_name = "main"
	end

	local mock_names = {}

	for _, entry in ipairs(entries) do
		mock_names[entry.name] =
			defaults.prefix .. entry.name
	end

	return {
		entries = vim.deepcopy(entries),
		root = first.root,
		destination = destination,
		package = package_name,
		mode = "package",
		mock_names = mock_names,
		build_flags = defaults.build_flags,
		extra_args = defaults.extra_args,
		auto_open = defaults.auto_open,
		auto_format = defaults.auto_format,
		overwrite = defaults.overwrite,
		autosave = defaults.autosave,
		interface_assertions = defaults.interface_assertions == true,
	}
end

function M.resolve_destination(options)
	local path = options.destination

	if not is_absolute(path) then
		path = vim.fs.joinpath(
			options.root,
			path
		)
	end

	return normalize(path)
end

local reserved = {
	source = true,
	destination = true,
	package = true,
	mock_names = true,
	build_flags = true,
	archive = true,
	self_package = true,
	version = true,
	debug_parser = true,
	help = true,
	h = true,
}

local function validate_extra_args(args)
	if type(args) ~= "table"
		or not vim.islist(args) then
		return nil, "Expected argument array"
	end

	for _, argument in ipairs(args) do
		if type(argument) ~= "string" then
			return nil, "Invalid argument"
		end

		local flag = argument:match(
			"^%-%-?([%w_]+)="
		)

		if not flag then
			return nil,
				"Use -flag=value: " .. argument
		end

		if reserved[flag] then
			return nil,
				"Reserved argument: " .. argument
		end
	end

	return true
end

function M.validate(options)
	if vim.fn.executable("mockgen") ~= 1 then
		return nil, "mockgen is not installed"
	end

	if #options.entries == 0 then
		return nil, "No interfaces selected"
	end

	if not identifier(options.package)
		or options.package == "_" then
		return nil, "Invalid package name"
	end

	if options.destination == ""
		or not options.destination:match("%.go$") then
		return nil, "Destination must be a Go file"
	end

	if options.mode ~= "package"
		and options.mode ~= "source" then
		return nil, "Invalid generation mode"
	end

	local first = options.entries[1]

	local used_names = {}

	for _, entry in ipairs(options.entries) do
		if entry.root ~= options.root then
			return nil, "Interfaces belong to different modules"
		end

		if entry.directory ~= first.directory
			or entry.package ~= first.package then
			return nil, "Select interfaces from one package"
		end

		if entry.origin ~= first.origin
			or entry.import_path ~= first.import_path then
			return nil,
				"Interfaces belong to different source packages"
		end

		if options.mode == "source"
			and entry.file ~= first.file then
			return nil, "Source mode requires one source file"
		end

		if vim.fn.filereadable(entry.file) ~= 1 then
			return nil, "Source not found: " .. entry.file
		end

		local name = options.mock_names[entry.name]

		if name then
			if not identifier(name) or name == "_" then
				return nil, "Invalid mock name: " .. name
			end

			if used_names[name] then
				return nil, "Duplicate mock name: " .. name
			end

			used_names[name] = true
		end
	end

	if options.mode == "source"
		and options.build_flags ~= "" then
		return nil, "Build flags require package mode"
	end

	local valid, err = validate_extra_args(
		options.extra_args
	)

	if not valid then
		return nil, err
	end

	local destination = M.resolve_destination(options)

	local destination_directory =
		vim.fs.dirname(destination)

	if not origin.contains(options.root, destination) then
		return nil,
			"Destination must be inside the target project"
	end

	if origin.is_external(first) then
		if options.mode ~= "package" then
			return nil,
				"External interfaces require package mode"
		end

		if type(first.import_path) ~= "string"
			or first.import_path == "" then
			return nil,
				"External interface requires import path"
		end

		if origin.contains(first.directory, destination) then
			return nil,
				"Cannot generate mocks inside external source"
		end
	end

	if first.package == "main" then
		if destination_directory ~= normalize(first.directory)
			or options.package ~= "main" then
			return nil,
				"Mocks for package main must be generated "
				.. "in the source package"
		end
	end

	if destination_directory == normalize(first.directory)
		and options.package ~= first.package
		and not (
			destination:match("_test%.go$")
			and options.package == first.package .. "_test"
		) then
		return nil,
			"Destination package must match the source package"
	end

	for _, entry in ipairs(options.entries) do
		if normalize(entry.file) == destination then
			return nil, "Cannot overwrite source interface"
		end
	end

	local stat = vim.uv.fs_lstat(destination)

	if stat and stat.type ~= "file" then
		return nil, "Destination is not a regular file"
	end

	if stat and not options.overwrite then
		return nil, "Destination already exists"
	end

	local buf = vim.fn.bufnr(destination)

	if buf ~= -1
		and vim.api.nvim_buf_is_loaded(buf)
		and vim.bo[buf].modified then
		return nil, "Destination has unsaved changes"
	end

	return true
end

function M.get_import_path(options, callback)
	local first = options.entries[1]
	if origin.is_external(first) then
		if not first.import_path
			or first.import_path == "" then
			callback(nil, "Missing external import path")
			return
		end

		callback(first.import_path)
		return
	end

	local ok, err = pcall(function()
		vim.system({
			"go",
			"list",
			"-f",
			"{{.ImportPath}}",
			".",
		}, {
			cwd = first.directory,
			text = true,
		}, function(result)
			vim.schedule(function()
				if result.code ~= 0 then
					callback(
						nil,
						result.stderr
					)

					return
				end

				local path = vim.trim(
					result.stdout or ""
				)

				if path == "" then
					callback(
						nil,
						"Cannot determine import path"
					)

					return
				end

				callback(path)
			end)
		end)
	end)

	if not ok then
		callback(nil, tostring(err))
	end
end

function M.build_command(options, import_path)
	local args = {
		"mockgen",
		"-package=" .. options.package,
	}

	local first = options.entries[1]

	local destination = M.resolve_destination(options)

	local same_package =
		vim.fs.dirname(destination)
		== normalize(first.directory)
		and options.package == first.package

	if same_package then
		table.insert(
			args,
			"-self_package=" .. import_path
		)
	end

	local names = {}

	for interface, mock in pairs(options.mock_names) do
		table.insert(
			names,
			interface .. "=" .. mock
		)
	end

	table.sort(names)

	if #names > 0 then
		table.insert(
			args,
			"-mock_names=" .. table.concat(names, ",")
		)
	end

	if options.build_flags ~= "" then
		table.insert(
			args,
			"-build_flags=" .. options.build_flags
		)
	end

	vim.list_extend(args, options.extra_args)

	if options.mode == "source" then
		table.insert(
			args,
			"-source=" .. options.entries[1].file
		)
	else
		local interfaces = {}

		for _, entry in ipairs(options.entries) do
			table.insert(interfaces, entry.name)
		end

		table.insert(
			args,
			origin.is_external(first)
			and import_path
			or "."
		)
		table.insert(
			args,
			table.concat(interfaces, ",")
		)
	end

	return args
end

local function run_process(args, cwd, callback)
	local ok, err = pcall(function()
		vim.system(args, {
			cwd = cwd,
			text = true,
		}, function(result)
			vim.schedule(function()
				callback(result)
			end)
		end)
	end)

	if not ok then
		callback({
			code = -1,
			stderr = tostring(err),
		})
	end
end

local function get_error(process)
	local message = vim.trim(
		process.stderr or ""
	)

	if message == "" then
		message = vim.trim(
			process.stdout or ""
		)
	end

	if message == "" then
		message = "Process failed: "
			.. tostring(process.code)
	end

	return message
end

function M.generate(options, callback)
	options = vim.deepcopy(options)

	local destination = M.resolve_destination(options)

	if running[destination] then
		callback(nil, "Generation is already running")
		return
	end

	if options.autosave then
		local ok, err = pcall(vim.cmd, "wall")

		if not ok then
			callback(nil, tostring(err))
			return
		end
	end

	local valid, err = M.validate(options)

	if not valid then
		callback(nil, err)
		return
	end

	local directory = vim.fs.dirname(destination)

	local created, mkdir_error = pcall(
		vim.fn.mkdir,
		directory,
		"p"
	)

	if not created then
		callback(nil, tostring(mkdir_error))
		return
	end

	local temporary, fd

	-- Create a temporary file on the same filesystem.

	fd, temporary = vim.uv.fs_mkstemp(
		vim.fs.joinpath(directory, ".mockgen-XXXXXX")
	)

	if not fd then
		callback(nil, tostring(temporary))
		return
	end

	vim.uv.fs_close(fd)

	running[destination] = true

	local function finish(result, error_message)
		running[destination] = nil

		vim.fn.delete(temporary)

		callback(result, error_message)
	end

	local function commit()
		local buf = vim.fn.bufnr(destination)

		if buf ~= -1
			and vim.api.nvim_buf_is_loaded(buf)
			and vim.bo[buf].modified then
			finish(nil, "Destination has unsaved changes")
			return
		end

		local stat = vim.uv.fs_lstat(destination)

		if stat and stat.type ~= "file" then
			finish(nil, "Destination is not a regular file")
			return
		end

		local ok, move_error

		if options.overwrite then
			ok, move_error = vim.uv.fs_rename(
				temporary,
				destination
			)
		else
			-- Atomic creation without replacing an existing file.
			ok, move_error = vim.uv.fs_link(
				temporary,
				destination
			)
		end

		if not ok then
			finish(nil, tostring(move_error))
			return
		end

		local saved, save_error = config.write_json(
			metadata_path(destination),
			{
				version = 1,
				destination = destination,
				options = options,
				created_at = os.time(),
			}
		)

		if not saved then
			vim.notify(
				"Mock generated, but metadata was not saved:\n"
				.. tostring(save_error),
				vim.log.levels.WARN
			)
		end

		if buf ~= -1
			and vim.api.nvim_buf_is_loaded(buf) then
			vim.api.nvim_buf_call(buf, function()
				vim.cmd("checktime")
			end)
		end

		finish(destination)
	end

	local function verify()
		local verifier = require(
			"go_tools.mockgen.verifier"
		)

		verifier.verify(
			options,
			temporary,
			function(valid, err)
				if not valid then
					finish(nil, err)
					return
				end

				commit()
			end
		)
	end

	local function format()
		if not options.auto_format then
			verify()
			return
		end

		run_process({
			"gofmt",
			"-w",
			temporary,
		}, directory, function(process)
			if process.code ~= 0 then
				finish(nil, get_error(process))
				return
			end

			verify()
		end)
	end

	M.get_import_path(options, function(import_path, err)
		if not import_path then
			finish(nil, err)
			return
		end

		local args = M.build_command(
			options,
			import_path
		)

		run_process(
			args,
			origin.working_directory(options.entries[1]),
			function(process)
				if process.code ~= 0 then
					finish(nil, get_error(process))
					return
				end

				if not process.stdout
					or process.stdout == "" then
					finish(
						nil,
						"mockgen returned empty output"
					)

					return
				end

				local source = process.stdout

				if options.interface_assertions then
					local updated, assertion_error =
						assertions.apply(
							source,
							options,
							import_path
						)

					if not updated then
						finish(
							nil,
							"Cannot generate assertions:\n"
							.. tostring(assertion_error)
						)

						return
					end

					source = updated
				end

				local file, open_error = io.open(
					temporary,
					"wb"
				)

				if not file then
					finish(nil, tostring(open_error))
					return
				end

				local written, write_error =
					file:write(source)

				local closed, close_error =
					file:close()

				if not written or not closed then
					finish(
						nil,
						tostring(
							write_error or close_error
						)
					)

					return
				end

				format()
			end
		)
	end)
end

return M
