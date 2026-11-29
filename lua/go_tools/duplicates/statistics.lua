local M = {}

function M.merge_intervals(intervals)
	local sorted = {}

	for _, interval in ipairs(intervals) do
		assert(
			interval.first <= interval.last,
			"Invalid interval"
		)

		table.insert(sorted, {
			first = interval.first,
			last = interval.last,
		})
	end

	table.sort(sorted, function(a, b)
		if a.first ~= b.first then
			return a.first < b.first
		end

		return a.last < b.last
	end)

	local result = {}

	for _, interval in ipairs(sorted) do
		local current = result[#result]

		if current
			and interval.first <= current.last + 1 then
			current.last = math.max(
				current.last,
				interval.last
			)
		else
			table.insert(result, interval)
		end
	end

	return result
end

function M.count_intervals(intervals)
	local total = 0

	for _, interval in ipairs(
		M.merge_intervals(intervals)
	) do
		total = total
			+ interval.last
			- interval.first
			+ 1
	end

	return total
end

function M.density(duplicated, total)
	if total == 0 then
		return 0
	end

	return duplicated / total * 100
end

local function last_row(occurrence)
	local row = occurrence.end_row

	if occurrence.end_col == 0
		and row > occurrence.row then
		row = row - 1
	end

	return row
end

local function new_file(file)
	return {
		path = file.path,

		relative_path =
			file.relative_path or file.path,

		package = file.package
			or vim.fs.dirname(
				file.relative_path or file.path
			)
			or ".",

		total_lines = file.line_count,
		total_tokens = #file.tokens,

		duplicated_lines = 0,
		duplicated_tokens = 0,

		line_intervals = {},
		token_intervals = {},

		occurrences = {},
		groups = {},

		group_count = 0,
		occurrence_count = 0,

		density = 0,
		token_density = 0,
	}
end

local function count_keys(input)
	local count = 0

	for _ in pairs(input) do
		count = count + 1
	end

	return count
end

local function occurrence_key(occurrence)
	return vim.json.encode({
		occurrence.path,
		occurrence.first_token,
		occurrence.last_token,
	})
end

local function new_package(name)
	return {
		name = name,

		files = 0,
		affected_files = 0,

		total_lines = 0,
		total_tokens = 0,

		duplicated_lines = 0,
		duplicated_tokens = 0,

		density = 0,
		token_density = 0,
	}
end

function M.build(files, groups, options)
	options = options or {}

	local result = {
		total_files = 0,
		affected_files = 0,
		skipped_files = 0,

		total_lines = 0,
		total_tokens = 0,

		duplicated_lines = 0,
		duplicated_tokens = 0,

		density = 0,
		token_density = 0,

		group_count = #groups,
		occurrence_count = 0,
		pair_count = 0,

		average_similarity = 0,
		largest_group = nil,

		kinds = {
			exact = 0,
			structural = 0,
			similar = 0,
		},

		files = {},
		packages = {},
	}

	local file_index = {}
	local source_index = {}
	local package_index = {}

	local pair_index = {}
	local similarity_sum = 0

	for _, file in ipairs(files) do
		if file.has_errors then
			result.skipped_files =
				result.skipped_files + 1
		else
			assert(
				type(file.line_count) == "number"
				and file.line_count >= 0
				and file.line_count % 1 == 0,
				"File line_count is required"
			)

			assert(
				not file_index[file.path],
				"Duplicate input path: " .. file.path
			)

			local entry = new_file(file)

			file_index[file.path] = entry
			source_index[file.path] = file

			table.insert(result.files, entry)

			result.total_files =
				result.total_files + 1

			result.total_lines =
				result.total_lines + entry.total_lines

			result.total_tokens =
				result.total_tokens + entry.total_tokens
		end
	end

	for index, group in ipairs(groups) do
		result.kinds[group.kind] =
			result.kinds[group.kind] + 1

		if not result.largest_group
			or group.occurrence_count
			> result.largest_group.occurrence_count
			or (
				group.occurrence_count
				== result.largest_group.occurrence_count

				and group.max_tokens
				> result.largest_group.max_tokens
			) then
			result.largest_group = group
		end

		for _, pair in ipairs(group.pairs) do
			local a = occurrence_key(pair.left)
			local b = occurrence_key(pair.right)

			if a > b then
				a, b = b, a
			end

			local key = vim.json.encode({ a, b })

			if not pair_index[key] then
				pair_index[key] = true

				result.pair_count =
					result.pair_count + 1

				similarity_sum =
					similarity_sum + pair.similarity
			end
		end

		for _, occurrence in ipairs(group.occurrences) do
			local file = file_index[occurrence.path]

			assert(
				file,
				"Unknown occurrence path: "
				.. occurrence.path
			)

			local key = occurrence_key(occurrence)

			file.groups[index] = true

			if not file.occurrences[key] then
				file.occurrences[key] = true

				table.insert(file.line_intervals, {
					first = occurrence.row,
					last = last_row(occurrence),
				})

				table.insert(file.token_intervals, {
					first = occurrence.first_token,
					last = occurrence.last_token,
				})
			end
		end
	end

	for _, file in ipairs(result.files) do
		file.line_intervals = M.merge_intervals(
			file.line_intervals
		)

		file.token_intervals = M.merge_intervals(
			file.token_intervals
		)

		file.duplicated_lines = M.count_intervals(
			file.line_intervals
		)

		-- Учитываем только подходящие токены.
		local source = source_index[file.path]

		for _, candidate in ipairs(files) do
			if candidate.path == file.path then
				source = candidate
				break
			end
		end

		for _, interval in ipairs(file.token_intervals) do
			for index = interval.first, interval.last do
				local token = source.tokens[index]

				assert(token, "Invalid token interval")

				if not (
						options.ignore_comments
						and token.kind == "comment"
					) then
					file.duplicated_tokens =
						file.duplicated_tokens + 1
				end
			end
		end

		if options.ignore_comments then
			file.total_tokens = 0

			for _, token in ipairs(source.tokens) do
				if token.kind ~= "comment" then
					file.total_tokens =
						file.total_tokens + 1
				end
			end
		end

		file.group_count = count_keys(file.groups)

		file.occurrence_count =
			count_keys(file.occurrences)

		file.density = M.density(
			file.duplicated_lines,
			file.total_lines
		)

		file.token_density = M.density(
			file.duplicated_tokens,
			file.total_tokens
		)

		if file.occurrence_count > 0 then
			result.affected_files =
				result.affected_files + 1
		end

		result.duplicated_lines =
			result.duplicated_lines
			+ file.duplicated_lines

		result.duplicated_tokens =
			result.duplicated_tokens
			+ file.duplicated_tokens

		result.occurrence_count =
			result.occurrence_count
			+ file.occurrence_count

		local package = package_index[file.package]

		if not package then
			package = new_package(file.package)
			package_index[file.package] = package

			table.insert(result.packages, package)
		end

		package.files = package.files + 1

		if file.occurrence_count > 0 then
			package.affected_files =
				package.affected_files + 1
		end

		package.total_lines =
			package.total_lines + file.total_lines

		package.total_tokens =
			package.total_tokens + file.total_tokens

		package.duplicated_lines =
			package.duplicated_lines
			+ file.duplicated_lines

		package.duplicated_tokens =
			package.duplicated_tokens
			+ file.duplicated_tokens
	end

	result.total_tokens = 0

	for _, file in ipairs(result.files) do
		result.total_tokens =
			result.total_tokens + file.total_tokens
	end

	for _, package in ipairs(result.packages) do
		package.density = M.density(
			package.duplicated_lines,
			package.total_lines
		)

		package.token_density = M.density(
			package.duplicated_tokens,
			package.total_tokens
		)
	end

	result.density = M.density(
		result.duplicated_lines,
		result.total_lines
	)

	result.token_density = M.density(
		result.duplicated_tokens,
		result.total_tokens
	)

	if result.pair_count > 0 then
		result.average_similarity =
			similarity_sum / result.pair_count
	end

	table.sort(result.files, function(a, b)
		if a.density ~= b.density then
			return a.density > b.density
		end

		return a.path < b.path
	end)

	table.sort(result.packages, function(a, b)
		if a.density ~= b.density then
			return a.density > b.density
		end

		return a.name < b.name
	end)

	return result
end

return M
