local M = {}

function M.distance(left, right, limit)
	if #left < #right then
		left, right = right, left
	end

	local n = #left
	local m = #right

	if limit ~= nil then
		assert(
			type(limit) == "number"
			and limit >= 0
			and limit % 1 == 0,
			"Invalid distance limit"
		)

		if n - m > limit then
			return limit + 1
		end
	end

	if m == 0 then
		return n
	end

	local previous = {}
	local current = {}

	for j = 0, m do
		previous[j] = j
	end

	for i = 1, n do
		current[0] = i

		local row_min = i

		for j = 1, m do
			local cost = left[i] == right[j]
				and 0 or 1

			current[j] = math.min(
				previous[j] + 1,
				current[j - 1] + 1,
				previous[j - 1] + cost
			)

			row_min = math.min(
				row_min,
				current[j]
			)
		end

		if limit ~= nil and row_min > limit then
			return limit + 1
		end

		previous, current = current, previous
	end

	local distance = previous[m]

	if limit ~= nil and distance > limit then
		return limit + 1
	end

	return distance
end

function M.score(left, right)
	local length = math.max(#left, #right)

	if length == 0 then
		return 1
	end

	local distance = M.distance(left, right)

	return 1 - distance / length
end

function M.compare(left, right, threshold)
	threshold = threshold or 0.8

	assert(
		type(threshold) == "number"
		and threshold >= 0
		and threshold <= 1,
		"Invalid similarity threshold"
	)

	local length = math.max(#left, #right)

	if length == 0 then
		return {
			matched = true,
			similarity = 1,
			distance = 0,
		}
	end

	local limit = math.floor(
		(1 - threshold) * length + 1e-9
	)

	local distance = M.distance(
		left,
		right,
		limit
	)

	if distance > limit then
		return {
			matched = false,
			similarity = nil,
			distance = nil,
		}
	end

	return {
		matched = true,
		similarity = 1 - distance / length,
		distance = distance,
	}
end

local fingerprint = require(
	"go_tools.duplicates.engine.fingerprint"
)

function M.histogram(keys)
	local result = {}

	for _, key in ipairs(keys) do
		result[key] = (result[key] or 0) + 1
	end

	return result
end

function M.intersection(left, right)
	local count = 0

	for key, value in pairs(left) do
		count = count + math.min(
			value,
			right[key] or 0
		)
	end

	return count
end

function M.qgrams(keys, size)
	size = size or 3

	assert(
		type(size) == "number"
		and size >= 1
		and size % 1 == 0,
		"Invalid q-gram size"
	)

	local result = {}

	for _, item in ipairs(
		fingerprint.build(keys, size)
	) do
		result[item.hash] =
			(result[item.hash] or 0) + 1
	end

	return result
end

function M.profile(keys, q)
	q = q or 3

	return {
		keys = keys,
		length = #keys,

		histogram = M.histogram(keys),

		qgrams = M.qgrams(keys, q),

		qgram_count = math.max(
			0,
			#keys - q + 1
		),

		q = q,
	}
end

function M.length_bound(left, right)
	return math.abs(
		left.length - right.length
	)
end

function M.token_bound(left, right)
	local common = M.intersection(
		left.histogram,
		right.histogram
	)

	return math.max(
		left.length,
		right.length
	) - common
end

function M.qgram_bound(left, right)
	assert(
		left.q == right.q,
		"Different q-gram sizes"
	)

	local common = M.intersection(
		left.qgrams,
		right.qgrams
	)

	local difference =
		left.qgram_count
		+ right.qgram_count
		- 2 * common

	return math.ceil(
		difference / (2 * left.q)
	)
end

function M.is_candidate(left, right, threshold)
	threshold = threshold or 0.8

	assert(
		type(threshold) == "number"
		and threshold >= 0
		and threshold <= 1,
		"Invalid similarity threshold"
	)

	local length = math.max(
		left.length,
		right.length
	)

	local limit = math.floor(
		(1 - threshold) * length + 1e-9
	)

	if M.length_bound(left, right) > limit then
		return false, "length"
	end

	if M.token_bound(left, right) > limit then
		return false, "tokens"
	end

	if M.qgram_bound(left, right) > limit then
		return false, "qgrams"
	end

	return true
end

local normalizer = require(
	"go_tools.duplicates.engine.normalizer"
)

local defaults = {
	threshold = 0.8,

	min_tokens = 30,
	min_lines = 5,

	qgram_size = 3,

	ignore_comments = false,

	normalize_identifiers = true,
	normalize_literals = true,

	preserve_builtin_types = true,
	preserve_builtin_functions = true,

	allow_same_file = true,

	include_functions = true,
	include_methods = true,
	include_anonymous = true,
	include_blocks = true,

	same_kind_only = true,
}

local function positive_integer(value)
	return type(value) == "number"
		and value >= 1
		and value % 1 == 0
end

local function get_options(options)
	local result = vim.tbl_extend(
		"force",
		defaults,
		options or {}
	)

	assert(
		type(result.threshold) == "number"
		and result.threshold > 0
		and result.threshold <= 1,
		"Invalid similarity threshold"
	)

	assert(
		positive_integer(result.min_tokens),
		"Invalid minimum token count"
	)

	assert(
		positive_integer(result.min_lines),
		"Invalid minimum line count"
	)

	assert(
		positive_integer(result.qgram_size),
		"Invalid q-gram size"
	)

	return result
end

local function enabled(kind, options)
	if kind == "function_declaration" then
		return options.include_functions
	end

	if kind == "method_declaration" then
		return options.include_methods
	end

	if kind == "func_literal" then
		return options.include_anonymous
	end

	if kind == "block" then
		return options.include_blocks
	end

	return false
end

local function line_count(first, last)
	local row = last.end_row

	if last.end_col == 0
		and row > first.row then
		row = row - 1
	end

	return row - first.row + 1
end

local function occurrence(file, block, tokens)
	local first = tokens[1]
	local last = tokens[#tokens]

	return {
		path = file.path,

		relative_path =
			file.relative_path or file.path,

		kind = block.kind,

		first_token = first.token_index,
		last_token = last.token_index,

		row = first.row,
		col = first.col,

		end_row = last.end_row,
		end_col = last.end_col,

		token_count = #tokens,

		line_count = line_count(first, last),
	}
end

function M.extract(file, options)
	options = get_options(options)

	local result = {}

	if file.has_errors then
		return result
	end

	for _, block in ipairs(file.blocks or {}) do
		if enabled(block.kind, options)
			and block.token_count
			>= options.min_tokens then
			local normalized =
				normalizer.structural(
					file.tokens,
					options,
					block.first_token,
					block.last_token
				)

			if #normalized >= options.min_tokens then
				local location = occurrence(
					file,
					block,
					normalized
				)

				if location.line_count
					>= options.min_lines then
					local keys =
						normalizer.keys(normalized)

					table.insert(result, {
						kind = block.kind,

						occurrence = location,

						profile = M.profile(
							keys,
							options.qgram_size
						),
					})
				end
			end
		end
	end

	return result
end

local function overlaps(left, right)
	if left.path ~= right.path then
		return false
	end

	return left.first_token <= right.last_token
		and right.first_token <= left.last_token
end

local function can_compare(left, right, options)
	local a = left.occurrence
	local b = right.occurrence

	if options.same_kind_only
		and left.kind ~= right.kind then
		return false
	end

	if a.path == b.path then
		if not options.allow_same_file then
			return false
		end

		if overlaps(a, b) then
			return false
		end
	end

	return true
end

local function occurrence_less(a, b)
	if a.path ~= b.path then
		return a.path < b.path
	end

	if a.first_token ~= b.first_token then
		return a.first_token < b.first_token
	end

	return a.last_token < b.last_token
end

local function pair_less(a, b)
	if a.similarity ~= b.similarity then
		return a.similarity > b.similarity
	end

	if a.token_count ~= b.token_count then
		return a.token_count > b.token_count
	end

	if a.left.path ~= b.left.path
		or a.left.first_token ~= b.left.first_token
		or a.left.last_token ~= b.left.last_token then
		return occurrence_less(a.left, b.left)
	end

	return occurrence_less(a.right, b.right)
end

function M.detect(files, options)
	options = get_options(options)

	local fragments = {}
	local paths = {}

	local result = {
		pairs = {},

		files = 0,
		skipped = 0,

		fragments = 0,
		candidates = 0,
		compared = 0,
		identical = 0,

		rejected = {
			length = 0,
			tokens = 0,
			qgrams = 0,
			distance = 0,
		},
	}

	for _, file in ipairs(files) do
		assert(
			type(file.path) == "string",
			"File path is required"
		)

		assert(
			type(file.tokens) == "table",
			"File tokens are required"
		)

		assert(
			not paths[file.path],
			"Duplicate input path: " .. file.path
		)

		paths[file.path] = true

		if file.has_errors then
			result.skipped = result.skipped + 1
		else
			result.files = result.files + 1

			for _, fragment in ipairs(
				M.extract(file, options)
			) do
				table.insert(
					fragments,
					fragment
				)
			end
		end
	end

	result.fragments = #fragments

	table.sort(fragments, function(a, b)
		if a.profile.length ~= b.profile.length then
			return a.profile.length
				< b.profile.length
		end

		return occurrence_less(
			a.occurrence,
			b.occurrence
		)
	end)

	for i = 1, #fragments do
		local left = fragments[i]

		for j = i + 1, #fragments do
			local right = fragments[j]

			local maximum_length =
				left.profile.length
				/ options.threshold

			if right.profile.length
				> maximum_length + 1e-9 then
				break
			end

			if can_compare(
					left,
					right,
					options
				) then
				result.candidates =
					result.candidates + 1

				local candidate, reason =
					M.is_candidate(
						left.profile,
						right.profile,
						options.threshold
					)

				if not candidate then
					result.rejected[reason] =
						result.rejected[reason] + 1
				else
					result.compared =
						result.compared + 1

					local comparison = M.compare(
						left.profile.keys,
						right.profile.keys,
						options.threshold
					)

					if not comparison.matched then
						result.rejected.distance =
							result.rejected.distance + 1
					elseif comparison.distance == 0 then
						result.identical =
							result.identical + 1
					else
						local a = left.occurrence
						local b = right.occurrence

						if occurrence_less(b, a) then
							a, b = b, a
						end

						table.insert(result.pairs, {
							kind = "similar",

							similarity =
								comparison.similarity,

							distance =
								comparison.distance,

							token_count = math.max(
								a.token_count,
								b.token_count
							),

							left = a,
							right = b,
						})
					end
				end
			end
		end
	end

	table.sort(result.pairs, pair_less)

	return result
end

return M
