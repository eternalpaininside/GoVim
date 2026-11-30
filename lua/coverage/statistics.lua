local M = {}

local function new_stats()
	return {
		statements = 0,
		covered = 0,
		uncovered = 0,
		percent = 0,
	}
end

local function update_stats(stats, block)
	stats.statements =
		stats.statements + block.statements

	if block.count > 0 then
		stats.covered =
			stats.covered + block.statements
	else
		stats.uncovered =
			stats.uncovered + block.statements
	end
end

local function finalize_stats(stats)
	if stats.statements > 0 then
		stats.percent =
			stats.covered / stats.statements * 100
	end
end

local function resolve_path(result, path)
	if path:sub(1, 1) == "/" then
		return vim.uv.fs_realpath(path)
			or vim.fs.normalize(path)
	end

	if not result.module then
		return nil
	end

	local prefix = result.module .. "/"

	if path:sub(1, #prefix) ~= prefix then
		return nil
	end

	local relative = path:sub(#prefix + 1)

	local file = vim.fs.joinpath(
		result.root,
		relative
	)

	return vim.uv.fs_realpath(file)
		or vim.fs.normalize(file)
end

local function get_name(node, source)
	local name_node = node:field("name")[1]

	if not name_node then
		return nil
	end

	local name = vim.treesitter.get_node_text(
		name_node,
		source
	)

	if node:type() ~= "method_declaration" then
		return name
	end

	local receiver = node:field("receiver")[1]

	local param = receiver
		and receiver:named_child(0)

	local typ = param
		and param:field("type")[1]

	if not typ then
		return name
	end

	local receiver_name =
		vim.treesitter.get_node_text(
			typ,
			source
		)

	receiver_name = receiver_name
		:gsub("^%*", "")
		:gsub("%[.*%]$", "")

	return receiver_name .. "." .. name
end

local function position_before(ar, ac, br, bc)
	if ar ~= br then
		return ar < br
	end

	return ac < bc
end

local function contains_block(fn, block)
	local row = block.start_line - 1
	local col = block.start_col - 1

	local after_start = not position_before(
		row,
		col,
		fn.start_row,
		fn.start_col
	)

	local before_end = position_before(
		row,
		col,
		fn.end_row,
		fn.end_col
	)

	return after_start and before_end
end

local function collect_functions(file, file_data)
	local ok, lines = pcall(
		vim.fn.readfile,
		file
	)

	if not ok then
		return nil, "Cannot read source file"
	end

	local source = table.concat(lines, "\n")

	local parsed, root = pcall(function()
		local parser =
			vim.treesitter.get_string_parser(
				source,
				"go"
			)

		return parser:parse()[1]:root()
	end)

	if not parsed then
		return nil, "Cannot parse source file"
	end

	local functions = {}

	for node in root:iter_children() do
		local kind = node:type()

		if kind == "function_declaration"
			or kind == "method_declaration" then
			local name = get_name(node, source)

			local name_node =
				node:field("name")[1]

			if name and name_node then
				local sr, sc, er, ec =
					node:range()

				local row, col =
					name_node:start()

				table.insert(functions, {
					name = name,
					kind = kind == "method_declaration"
						and "method"
						or "function",

					file = file,

					row = row + 1,
					col = col,

					start_row = sr,
					start_col = sc,

					end_row = er,
					end_col = ec,

					stats = new_stats(),
				})
			end
		end
	end

	local unassigned = new_stats()

	for _, block in ipairs(file_data.blocks) do
		local assigned = false

		for _, fn in ipairs(functions) do
			if contains_block(fn, block) then
				update_stats(fn.stats, block)
				assigned = true
				break
			end
		end

		if not assigned then
			update_stats(unassigned, block)
		end
	end

	for _, fn in ipairs(functions) do
		finalize_stats(fn.stats)
	end

	finalize_stats(unassigned)

	return functions, nil, unassigned
end

local function get_package_name(result, path)
	if path == result.module then
		return "."
	end

	local prefix = (result.module or "") .. "/"

	if path:sub(1, #prefix) == prefix then
		return path:sub(#prefix + 1)
	end

	return path
end

function M.build(result)
	if not result then
		return nil
	end

	local report = {
		name = vim.fs.basename(result.root),
		kind = "project",

		root = result.root,
		scope = result.scope,

		created_at = result.created_at,
		started_at = result.started_at,

		stats = vim.deepcopy(result.stats),

		packages = {},

		counts = {
			packages = 0,
			files = 0,
			functions = 0,
			methods = 0,
			stale_files = 0,
			unavailable_files = 0,
		},

		module = result.module,
		hashes =result.hashes,
		cwd = result.cwd,
	}

	for path, package_data in pairs(result.packages) do
		local package = {
			name = get_package_name(result, path),
			path = path,
			kind = "package",

			stats = vim.deepcopy(
				package_data.stats
			),

			files = {},
		}

		report.counts.packages =
			report.counts.packages + 1

		for profile_path, file_data in pairs(
			package_data.files
		) do
			local file = resolve_path(
				result,
				profile_path
			)

			local entry = {
				name = vim.fs.basename(profile_path),
				kind = "file",

				path = file,
				profile_path = profile_path,

				stats = vim.deepcopy(
					file_data.stats
				),

				functions = {},
				stale = false,
			}

			report.counts.files =
				report.counts.files + 1

			if not file
				or vim.fn.filereadable(file) ~= 1 then
				entry.error = "Source unavailable"

				report.counts.unavailable_files =
					report.counts.unavailable_files + 1
			elseif not require("coverage.history").is_fresh(
					result,
					profile_path
				) then
				entry.stale = true

				report.counts.stale_files =
					report.counts.stale_files + 1
			else
				local functions, err, unassigned =
					collect_functions(
						file,
						file_data
					)

				if functions then
					entry.functions = functions
					entry.unassigned = unassigned

					for _, fn in ipairs(functions) do
						if fn.kind == "method" then
							report.counts.methods =
								report.counts.methods + 1
						else
							report.counts.functions =
								report.counts.functions + 1
						end
					end
				else
					entry.error = err

					report.counts.unavailable_files =
						report.counts.unavailable_files + 1
				end
			end

			table.insert(package.files, entry)
		end

		table.sort(package.files, function(a, b)
			return a.name < b.name
		end)

		table.insert(report.packages, package)
	end

	table.sort(report.packages, function(a, b)
		return a.name < b.name
	end)

	return report
end


-- Pure report projections shared by screen specifications.
local function report_get_children(node)
	if node.kind == "project" then
		return node.packages
	elseif node.kind == "package" then
		return node.files
	elseif node.kind == "file" then
		return node.functions
	end

	return {}
end


local function report_matches_filter(item, filter)
	local stats = item.stats

	if filter == "all" then
		return true
	elseif stats.statements == 0 then
		return false
	elseif filter == "incomplete" then
		return stats.uncovered > 0
	elseif filter == "covered" then
		return stats.uncovered == 0
	elseif filter == "uncovered" then
		return stats.covered == 0
	end

	return true
end


local function report_compare(a, b, mode)
	local sa, sb = a.stats, b.stats

	if mode == "coverage_asc" then
		if sa.percent ~= sb.percent then
			return sa.percent < sb.percent
		end
	elseif mode == "coverage_desc" then
		if sa.percent ~= sb.percent then
			return sa.percent > sb.percent
		end
	elseif mode == "statements" then
		if sa.statements ~= sb.statements then
			return sa.statements > sb.statements
		end
	elseif mode == "uncovered" then
		if sa.uncovered ~= sb.uncovered then
			return sa.uncovered > sb.uncovered
		end
	end

	return a.name < b.name
end


M.children = report_get_children
M.matches_filter = report_matches_filter
M.compare_entries = report_compare

function M.source_location(item, report, node)
	if not item then
		return
	end

	if item.stale or item.error then
		return nil, "Source unavailable or outdated"
	end

	local file = item.file or item.path

	if not file or vim.fn.filereadable(file) ~= 1 then
		return
	end

	if item.kind == "function" or item.kind == "method" then

		local result = {
			root = report.root,
			module = report.module,
			hashes = report.hashes,
		}

		local profile_path = item.profile_path

		if not profile_path and node.kind == "file" then
			profile_path = node.profile_path
		end

		if not profile_path
			or not require("coverage.history").is_fresh(
				result,
				profile_path
			) then
			return nil, "Coverage positions are outdated"
		end
	end

	return { path = file, row = item.row, col = item.col }
end


return M
