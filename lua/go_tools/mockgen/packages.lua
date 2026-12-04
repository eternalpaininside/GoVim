local interfaces = require(
	"go_tools.mockgen.interfaces"
)

local M = {}

local cache = {}

local function run(root, args, callback)
	local command = { "go", "list" }

	vim.list_extend(command, args)

	local ok, err = pcall(function()
		vim.system(command, {
			cwd = root,
			text = true,
		}, function(result)
			vim.schedule(function()
				if result.code ~= 0 then
					callback(
						nil,
						vim.trim(
							result.stderr or ""
						)
					)

					return
				end

				callback(result.stdout or "")
			end)
		end)
	end)

	if not ok then
		callback(nil, tostring(err))
	end
end

local function get_cache(root)
	if not cache[root] then
		cache[root] = {
			lists = {},
			packages = {},
		}
	end

	return cache[root]
end

local function is_internal(path)
	return path == "internal"
		or path:match("^internal/") ~= nil
		or path:match("/internal/") ~= nil
		or path:match("/internal$") ~= nil
end

local function is_supported(path)
	return path ~= ""
		and path ~= "unsafe"
		and path ~= "builtin"
		and path ~= "C"
		and not is_internal(path)
		and not path:match("^cmd/")
end

function M.invalidate(root)
	if root then
		cache[root] = nil
	else
		cache = {}
	end
end

function M.list(root, origin, callback)
	local current = get_cache(root)

	if current.lists[origin] then
		callback(
			vim.deepcopy(
				current.lists[origin]
			)
		)

		return
	end

	local args

	if origin == "stdlib" then
		args = { "std" }
	elseif origin == "dependency" then
		args = {
			"-deps",
			"-f",
			"{{if and (not .Standard) .Module}}"
			.. "{{if not .Module.Main}}"
			.. "{{.ImportPath}}"
			.. "{{end}}{{end}}",
			"./...",
		}
	else
		callback(nil, "Unknown package origin")
		return
	end

	run(root, args, function(output, err)
		if not output then
			callback(nil, err)
			return
		end

		local result = {}
		local seen = {}

		for _, line in ipairs(vim.split(
			output,
			"\n",
			{ plain = true, trimempty = true }
		)) do
			local path = vim.trim(line)

			if is_supported(path)
				and not seen[path] then
				seen[path] = true

				result[#result + 1] = {
					import_path = path,
					origin = origin,
				}
			end
		end

		table.sort(result, function(a, b)
			return a.import_path < b.import_path
		end)

		current.lists[origin] = result

		callback(vim.deepcopy(result))
	end)
end

function M.load(root, import_path, callback)
	local current = get_cache(root)

	if current.packages[import_path] then
		callback(
			vim.deepcopy(
				current.packages[import_path]
			)
		)

		return
	end

	if not is_supported(import_path)
		or import_path:sub(1, 1) == "-" then
		callback(nil, "Unsupported package")
		return
	end

	run(root, {
		"-json",
		import_path,
	}, function(output, err)
		if not output then
			callback(nil, err)
			return
		end

		local ok, metadata = pcall(
			vim.json.decode,
			output
		)

		if not ok
			or type(metadata) ~= "table"
			or not metadata.Dir then
			callback(nil, "Invalid package metadata")
			return
		end

		if metadata.Name == "main" then
			callback(
				nil,
				"Executable packages are unsupported"
			)

			return
		end

		local origin

		if metadata.Standard then
			origin = "stdlib"
		elseif metadata.Module
			and metadata.Module.Main then
			origin = "project"
		else
			origin = "dependency"
		end

		local files = {}

		vim.list_extend(
			files,
			metadata.GoFiles or {}
		)

		vim.list_extend(
			files,
			metadata.CgoFiles or {}
		)

		local result = {}

		for _, filename in ipairs(files) do
			local path = vim.fs.joinpath(
				metadata.Dir,
				filename
			)

			local entries = interfaces.from_file(
				path,
				{
					root = root,
					import_path = metadata.ImportPath,
					origin = origin,
				}
			)

			for _, entry in ipairs(entries) do
				result[#result + 1] = entry
			end
		end

		table.sort(result, function(a, b)
			return a.name < b.name
		end)

		current.packages[import_path] = result

		callback(vim.deepcopy(result))
	end)
end

return M
