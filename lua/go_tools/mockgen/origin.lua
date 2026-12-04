local M = {}

function M.is_external(entry)
	return entry.origin == "stdlib"
		or entry.origin == "dependency"
end

function M.relative_directory(entry)
	if not M.is_external(entry) then
		return vim.fs.relpath(
			entry.root,
			entry.directory
		)
	end

	local path = entry.import_path

	if type(path) ~= "string"
		or path == ""
		or path:sub(1, 1) == "/" then
		return nil
	end

	for _, part in ipairs(vim.split(
		path, "/", { plain = true }
	)) do
		if part == ""
			or part == "."
			or part == ".." then
			return nil
		end
	end

	local category = entry.origin == "stdlib"
		and "stdlib"
		or "dependencies"

	return vim.fs.joinpath(category, path)
end

function M.working_directory(entry)
	if M.is_external(entry) then
		return entry.root
	end

	return entry.directory
end

function M.canonical_path(path)
	path = vim.fs.normalize(
		vim.fn.fnamemodify(path, ":p")
	)

	local suffix = {}
	local current = path

	while true do
		local resolved = vim.uv.fs_realpath(current)

		if resolved then
			for index = #suffix, 1, -1 do
				resolved = vim.fs.joinpath(
					resolved,
					suffix[index]
				)
			end

			return vim.fs.normalize(resolved)
		end

		-- Reject unresolved symlinks.
		if vim.uv.fs_lstat(current) then
			return nil
		end

		local parent = vim.fs.dirname(current)

		if not parent or parent == current then
			return nil
		end

		suffix[#suffix + 1] =
			vim.fs.basename(current)

		current = parent
	end
end

function M.contains(root, path)
	root = M.canonical_path(root)
	path = M.canonical_path(path)

	if not root or not path then
		return false
	end

	return path == root
		or path:sub(1, #root + 1) == root .. "/"
end

return M
