local M = {}

local generator = require("go_tools.mockgen.generator")
local origin = require("go_tools.mockgen.origin")

local function snake_case(value)
	return value
		:gsub("(%u)(%u%l)", "%1_%2")
		:gsub("(%l)(%u)", "%1_%2")
		:lower()
end

function M.defaults()
	return {
		destination_strategy = "auto",
		file_strategy = "interface",
		interface_assertions = "auto",
		directory = "mocks",
	}
end

local function resolve_strategy(entry, settings)
	if settings.destination_strategy == "auto" then
		if origin.is_external(entry) then
			return "centralized"
		end

		return "same_package"
	end

	return settings.destination_strategy
end

local function create_task(entries, settings)
	local first = entries[1]
	local options = generator.create_options(entries)

	local strategy = resolve_strategy(first, settings)

	local relative = origin.relative_directory(first)

	if not relative then
		return nil, "Cannot resolve source package path"
	end
	local name = #entries == 1
		and snake_case(first.name)
		or first.package

	local directory
	local suffix

	if origin.is_external(first) then
		directory = vim.fs.joinpath(
			settings.directory,
			relative
		)

		suffix = "_mock.go"
		options.package = "mock_" .. first.package
	elseif strategy == "same_package" then
		directory = relative
		suffix = "_mock_test.go"
		options.package = first.package
	elseif strategy == "external_test" then
		directory = relative
		suffix = "_mock_test.go"
		options.package = first.package .. "_test"
	elseif strategy == "centralized" then
		directory = vim.fs.joinpath(
			settings.directory,
			relative
		)

		suffix = "_mock.go"
		options.package = "mock_" .. first.package
	else
		return nil, "Unknown destination strategy"
	end

	options.destination = vim.fs.joinpath(
		directory,
		name .. suffix
	)

	options.mode = "package"
	options.auto_open = false

	for _, key in ipairs({
		"overwrite",
		"autosave",
		"auto_format",
		"build_flags",
		"extra_args",
	}) do
		if settings[key] ~= nil then
			options[key] = vim.deepcopy(settings[key])
		end
	end

	if settings.prefix then
		for _, entry in ipairs(entries) do
			options.mock_names[entry.name] =
				settings.prefix .. entry.name
		end
	end

	options.interface_assertions =
		settings.interface_assertions == "always"
		or (
			settings.interface_assertions == "auto"
			and (
				origin.is_external(first)
				or strategy ~= "centralized"
			)
		)
	return {
		id = generator.resolve_destination(options),
		strategy = strategy,
		options = options,
	}
end

function M.create(entries, settings)
	settings = vim.tbl_extend(
		"force",
		M.defaults(),
		settings or {}
	)

	if #entries == 0 then
		return nil, "No interfaces selected"
	end

	local groups = {}
	local order = {}

	for _, entry in ipairs(entries) do
		local key = entry.directory
			.. ":" .. entry.package

		if settings.file_strategy == "interface" then
			key = key .. ":" .. entry.name
		end

		if not groups[key] then
			groups[key] = {}
			order[#order + 1] = key
		end

		table.insert(groups[key], entry)
	end

	table.sort(order)

	local tasks = {}
	local destinations = {}

	for _, key in ipairs(order) do
		local task, err = create_task(
			groups[key],
			settings
		)

		if not task then
			return nil, err
		end

		if destinations[task.id] then
			return nil,
				"Destination conflict: " .. task.id
		end

		destinations[task.id] = true
		tasks[#tasks + 1] = task
	end

	return tasks
end

return M
