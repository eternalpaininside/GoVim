local M = {}

local storage = require("core.config.storage")

M.schema = {
	{
		key = "directory",
		label = "Destination directory",
		kind = "string",
		default = "mocks",
	},
	{
		key = "suffix",
		label = "Filename suffix",
		kind = "string",
		default = "_mock.go",
	},
	{
		key = "prefix",
		label = "Mock name prefix",
		kind = "string",
		default = "Mock",
	},
	{
		key = "package",
		label = "Package name",
		kind = "string",
		default = "mocks",
	},
	{
		key = "mode",
		label = "Generation mode",
		kind = "enum",
		values = { "package", "source" },
		default = "package",
	},
	{
		key = "auto_open",
		label = "Auto open",
		kind = "boolean",
		default = true,
	},
	{
		key = "auto_format",
		label = "Auto format",
		kind = "boolean",
		default = true,
	},
	{
		key = "overwrite",
		label = "Overwrite",
		kind = "boolean",
		default = false,
	},
	{
		key = "autosave",
		label = "Autosave",
		kind = "boolean",
		default = true,
	},
	{
		key = "build_flags",
		label = "Build flags",
		kind = "string",
		default = "",
	},
	{
		key = "extra_args",
		label = "Extra arguments",
		kind = "array",
		default = {},
	},
	{
		key = "interface_assertions",
		label = "Interface assertions",
		kind = "boolean",
		default = true,
	},
}

local directory = vim.fs.joinpath(
	vim.fn.stdpath("data"),
	"mockgen"
)

local path = vim.fs.joinpath(
	directory,
	"config.json"
)

local index = {}

for _, item in ipairs(M.schema) do
	index[item.key] = item
end

function M.defaults()
	local values = {}

	for _, item in ipairs(M.schema) do
		values[item.key] = vim.deepcopy(item.default)
	end

	return values
end

local values = M.defaults()

function M.validate(item, value)
	if item.kind == "boolean" then
		return type(value) == "boolean"
	elseif item.kind == "string" then
		return type(value) == "string"
			and not value:find("\0", 1, true)
			and not value:find("\n", 1, true)
	elseif item.kind == "enum" then
		return vim.tbl_contains(item.values, value)
	elseif item.kind == "array" then
		if type(value) ~= "table"
			or not vim.islist(value) then
			return false
		end

		for _, argument in ipairs(value) do
			if type(argument) ~= "string"
				or argument == ""
				or argument:find("\0", 1, true) then
				return false
			end
		end

		return true
	end

	return false
end

M.read_json = storage.read
M.write_json = storage.write

function M.load()
	if vim.fn.filereadable(path) ~= 1 then
		return true
	end

	local data, err = M.read_json(path)

	if not data then
		return nil, err
	end

	local loaded = M.defaults()

	for _, item in ipairs(M.schema) do
		local value = data[item.key]

		if value ~= nil and M.validate(item, value) then
			loaded[item.key] = vim.deepcopy(value)
		end
	end

	values = loaded

	return true
end

function M.get()
	return vim.deepcopy(values)
end

function M.set(key, value)
	local item = index[key]

	if not item or not M.validate(item, value) then
		return nil, "Invalid setting: " .. key
	end

	local updated = M.get()

	updated[key] = vim.deepcopy(value)

	local ok, err = M.write_json(path, updated)

	if not ok then
		return nil, err
	end

	values = updated

	return true
end

function M.reset(key)
	local item = index[key]

	if not item then
		return nil, "Unknown setting"
	end

	return M.set(key, vim.deepcopy(item.default))
end

function M.reset_many(keys)
	local updated = M.get()

	for _, key in ipairs(keys) do
		local item = index[key]

		if not item then
			return nil, "Unknown setting: " .. key
		end

		updated[key] = vim.deepcopy(
			item.default
		)
	end

	local ok, err = M.write_json(
		path,
		updated
	)

	if not ok then
		return nil, err
	end

	values = updated

	return true
end

function M.reset_all()
	local updated = M.defaults()

	local ok, err = M.write_json(path, updated)

	if not ok then
		return nil, err
	end

	values = updated

	return true
end

function M.get_directory()
	return directory
end

function M.get_path()
	return path
end

local ok, err = M.load()

if not ok then
	vim.notify(err, vim.log.levels.WARN, {
		title = "Mock Generator",
	})
end

return M
