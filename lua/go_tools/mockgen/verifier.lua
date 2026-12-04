local M = {}

local generator = require("go_tools.mockgen.generator")
local origin = require("go_tools.mockgen.origin")

local function run(args, cwd, callback)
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

local function get_error(result)
	local message = vim.trim(result.stderr or "")

	if message == "" then
		message = vim.trim(result.stdout or "")
	end

	if message == "" then
		message = "Compilation failed"
	end

	return message
end

local function recommendation(options)
	local first = options.entries[1]
	if origin.is_external(first) then
		return "Check exported interface signatures, "
			.. "dependency versions and project imports"
	end

	local destination = generator.resolve_destination(
		options
	)

	local same_package =
		vim.fs.dirname(destination) == first.directory
		and options.package == first.package

	if not same_package then
		return "Consider generating mocks in the source package"
	end

	return "Check interface signatures and project compilation errors"
end

function M.verify(options, temporary, callback)
	if vim.fn.executable("go") ~= 1 then
		callback(nil, "Go executable not found")
		return
	end

	if options.build_flags ~= "" then
		callback(nil,
			"Verification with custom build flags is not supported yet"
		)
		return
	end

	local destination = generator.resolve_destination(
		options
	)

	local directory = vim.fs.dirname(destination)

	local workspace = vim.fn.tempname()

	local created, mkdir_error = pcall(
		vim.fn.mkdir,
		workspace,
		"p",
		448
	)

	if not created then
		callback(nil, tostring(mkdir_error))
		return
	end

	local function finish(result, err)
		vim.fn.delete(workspace, "rf")
		callback(result, err)
	end

	local overlay_path = vim.fs.joinpath(
		workspace,
		"overlay.json"
	)

	local overlay = {
		Replace = {
			[destination] = temporary,
		},
	}

	local written, write_error = pcall(
		vim.fn.writefile,
		{ vim.json.encode(overlay) },
		overlay_path
	)

	if not written or write_error ~= 0 then
		finish(nil, "Cannot write Go overlay")
		return
	end

	local directories = { directory }

	local source_directory = vim.fs.normalize(
		options.entries[1].directory
	)

	if not origin.is_external(options.entries[1])
		and source_directory ~= directory then
		table.insert(directories, source_directory)
	end

	local index = 0

	local function next_package()
		index = index + 1

		local cwd = directories[index]

		if not cwd then
			finish(true)
			return
		end

		local binary = vim.fs.joinpath(
			workspace,
			"verify-" .. index .. ".test"
		)

		run({
			"go",
			"test",
			"-c",
			"-vet=off",
			"-mod=readonly",
			"-overlay=" .. overlay_path,
			"-o",
			binary,
			".",
		}, cwd, function(result)
			if result.code ~= 0 then
				finish(nil,
					"Compilation verification failed:\n"
					.. get_error(result)
					.. "\n\nRecommendation: "
					.. recommendation(options)
				)

				return
			end

			next_package()
		end)
	end

	next_package()
end

return M
