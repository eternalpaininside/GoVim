local M = {}

M.metrics = {
    "files",
    "size",
    "lines",
    "code",
    "comments",
    "blank",
    "functions",
    "methods",
    "structs",
    "interfaces",
    "types",
    "constants",
    "variables",
    "tests",
    "benchmarks",
    "fuzz_tests",
    "complexity",
    "function_lines",
}

function M.empty()
    local result = {}

    for _, key in ipairs(M.metrics) do
        result[key] = 0
    end

    result.max_complexity = 0
    result.max_function_length = 0
    result.test_code = 0
    result.production_code = 0

    return result
end

local function add(target, file)
    target.files = target.files + 1

    for _, key in ipairs(M.metrics) do
        if key ~= "files" then
            target[key] = target[key] + (file[key] or 0)
        end
    end

    target.max_complexity = math.max(
        target.max_complexity,
        file.max_complexity or 0
    )

    target.max_function_length = math.max(
        target.max_function_length,
        file.max_function_length or 0
    )

    if file.language == "Go" then
        if file.is_test then
            target.test_code =
                target.test_code + file.code
        else
            target.production_code =
                target.production_code + file.code
        end
    end
end

local function ratio(numerator, denominator)
    if denominator == 0 then
        return 0
    end

    return numerator / denominator
end

local function finalize(result)
    local functions =
        result.functions + result.methods

    result.average_complexity = ratio(
        result.complexity,
        functions
    )

    result.average_function_length = ratio(
        result.function_lines,
        functions
    )

    result.comment_ratio = ratio(
        result.comments,
        result.code + result.comments
    ) * 100

    result.test_ratio = ratio(
        result.test_code,
        result.production_code
    ) * 100

    result.test_ratio_available =
        result.production_code > 0
end

function M.build(root, files, report)
    local result = {
        version = 1,
        root = root,
        timestamp = os.time(),

        totals = M.empty(),
        files = files,
        packages = {},
        languages = {},

        report = report or {},
        unparsed = {},
        largest_files = {},
        complex_functions = {},
    }

    local directories = {}
    local package_map = {}
    local language_map = {}

    for _, file in ipairs(files) do
        add(result.totals, file)

        local directory =
            vim.fs.dirname(file.path) or "."

        directory = directory == "" and "." or directory

        local parent = directory

        while parent ~= "." and parent ~= "" do
            directories[parent] = true

            local next_parent = vim.fs.dirname(parent)

            if not next_parent or next_parent == parent then
                break
            end

            parent = next_parent
        end

        if not file.parsed then
            table.insert(result.unparsed, file.path)
        end

        local language = language_map[file.language]

        if not language then
            language = M.empty()
            language.name = file.language
            language_map[file.language] = language
        end

        add(language, file)

        if file.language == "Go" and file.package then
            local key = directory .. ":" .. file.package

            local package = package_map[key]

            if not package then
                package = M.empty()
                package.name = file.package
                package.path = directory
                package.entries = {}

                package_map[key] = package
            end

            add(package, file)

            table.insert(package.entries, file)
        end

        table.insert(result.largest_files, file)

        for _, symbol in ipairs(file.symbols or {}) do
            if symbol.complexity then
                table.insert(result.complex_functions, {
                    name = symbol.name,
                    path = file.path,
                    row = symbol.row,
                    col = symbol.col,
                    complexity = symbol.complexity,
                    length = symbol.length,
                })
            end
        end
    end

    for _, package in pairs(package_map) do
        finalize(package)
        table.insert(result.packages, package)
    end

    for _, language in pairs(language_map) do
        finalize(language)

        language.percent = ratio(
            language.lines,
            result.totals.lines
        ) * 100

        table.insert(result.languages, language)
    end

    finalize(result.totals)

    result.totals.packages = #result.packages
    result.totals.directories = vim.tbl_count(directories)

    table.sort(result.packages, function(a, b)
        return a.path < b.path
    end)

    table.sort(result.languages, function(a, b)
        return a.lines > b.lines
    end)

    table.sort(result.largest_files, function(a, b)
        return a.code > b.code
    end)

    table.sort(result.complex_functions, function(a, b)
        return a.complexity > b.complexity
    end)

    return result
end


-- Pure report projections shared by screen specifications.
local function report_identity(entry)
	return (entry.path or "")
		.. ":"
		.. (entry.name or "")
end


local function report_sorted(entries, state)
	local result = vim.list_extend({}, entries)

	table.sort(result, function(a, b)
		local av
		local bv

		if state.sort == "name" then
			av = report_identity(a)
			bv = report_identity(b)
		else
			av = a[state.sort] or 0
			bv = b[state.sort] or 0
		end

		if av == bv then
			return report_identity(a) < report_identity(b)
		end

		if state.descending then
			return av > bv
		else
			return av < bv
		end
	end)

	return result
end


local function report_matches(state, value)
	return state.filter == ""
		or value:lower():find(
			state.filter:lower(), 1, true
		) ~= nil
end


M.identity = report_identity
M.sort_entries = report_sorted
M.matches_filter = report_matches

return M
