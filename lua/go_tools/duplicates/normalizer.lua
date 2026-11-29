local M = {}

local defaults = {
	normalize_identifiers = true,
	normalize_literals = true,
	ignore_comments = false,
	preserve_builtin_types = true,
	preserve_builtin_functions = true,
}

local builtin_types = {
	bool = true,
	byte = true,
	complex64 = true,
	complex128 = true,
	error = true,
	float32 = true,
	float64 = true,
	int = true,
	int8 = true,
	int16 = true,
	int32 = true,
	int64 = true,
	rune = true,
	string = true,
	uint = true,
	uint8 = true,
	uint16 = true,
	uint32 = true,
	uint64 = true,
	uintptr = true,
	any = true,
	comparable = true,
}

local builtin_functions = {
	append = true,
	cap = true,
	clear = true,
	close = true,
	complex = true,
	copy = true,
	delete = true,
	imag = true,
	len = true,
	make = true,
	max = true,
	min = true,
	new = true,
	panic = true,
	print = true,
	println = true,
	real = true,
	recover = true,
}

local literal_groups = {
	int_literal = "INT",
	float_literal = "FLOAT",
	imaginary_literal = "IMAGINARY",
	rune_literal = "RUNE",
	interpreted_string_literal = "STRING",
	raw_string_literal = "STRING",
	["true"] = "BOOL",
	["false"] = "BOOL",
	["nil"] = "NIL",
}

local function get_options(options)
	return vim.tbl_extend(
		"force",
		defaults,
		options or {}
	)
end

local function preserve_identifier(token, options)
	if token.text == "_" then
		return true
	end

	if options.preserve_builtin_types
		and token.kind == "type_identifier"
		and builtin_types[token.text] then
		return true
	end

	if options.preserve_builtin_functions
		and token.kind == "identifier"
		and builtin_functions[token.text] then
		return true
	end

	return false
end

local function encode(kind, value)
	return kind
		.. ":"
		.. tostring(#value)
		.. ":"
		.. value
end

function M.normalize(tokens, options, first, last)
	options = get_options(options)

	first = first or 1
	last = last or #tokens

	assert(
		first >= 1 and last <= #tokens
		and first <= last + 1,
		"Invalid token range"
	)

	local result = {}
	local identifiers = {}
	local identifier_count = 0

	for index = first, last do
		local token = tokens[index]

		local skip = token.kind == "comment"
			and options.ignore_comments

		if not skip then
			local value = token.text
			local kind = token.kind
			local normalized = false

			if token.identifier
				and options.normalize_identifiers
				and not preserve_identifier(
					token,
					options
				) then
				local id = identifiers[token.text]

				if not id then
					identifier_count =
						identifier_count + 1

					id = identifier_count
					identifiers[token.text] = id
				end

				value = "ID" .. id
				normalized = true
			elseif token.literal
				and options.normalize_literals then
				value = literal_groups[token.kind]
					or token.kind

				kind = "literal:" .. value
				normalized = true
			end

			table.insert(result, {
				kind = kind,
				value = value,
				original = token.text,

				normalized = normalized,
				identifier = token.identifier,
				literal = token.literal,

				row = token.row,
				col = token.col,

				end_row = token.end_row,
				end_col = token.end_col,

				token_index = index,

				key = encode(
					(normalized and "normalized:" or "raw:")
					.. kind,
					value
				),
			})
		end
	end

	return result
end

function M.exact(tokens, options, first, last)
	options = vim.tbl_extend(
		"force",
		options or {},
		{
			normalize_identifiers = false,
			normalize_literals = false,
		}
	)

	return M.normalize(
		tokens,
		options,
		first,
		last
	)
end

function M.structural(tokens, options, first, last)
	return M.normalize(
		tokens,
		options,
		first,
		last
	)
end

function M.keys(tokens)
	local result = {}

	for index, token in ipairs(tokens) do
		result[index] = token.key
	end

	return result
end

function M.text(tokens)
	local result = {}

	for index, token in ipairs(tokens) do
		result[index] = token.value
	end

	return table.concat(result, " ")
end

function M.equal(left, right)
	if #left ~= #right then
		return false
	end

	for index = 1, #left do
		if left[index].key ~= right[index].key then
			return false
		end
	end

	return true
end

return M
