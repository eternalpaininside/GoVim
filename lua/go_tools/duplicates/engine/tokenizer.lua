local M = {}

local scanner = require(
	"go_tools.duplicates.engine.scanner"
)

local literal_types = {
	int_literal = true,
	float_literal = true,
	imaginary_literal = true,
	rune_literal = true,
	interpreted_string_literal = true,
	raw_string_literal = true,
	["nil"] = true,
	["true"] = true,
	["false"] = true,
}

local identifier_types = {
	identifier = true,
	field_identifier = true,
	type_identifier = true,
	package_identifier = true,
	label_name = true,
}

local block_types = {
	function_declaration = true,
	method_declaration = true,
	func_literal = true,
	block = true,
}

function M.is_literal(kind)
	return literal_types[kind] == true
end

function M.is_identifier(kind)
	return identifier_types[kind] == true
end

local function create_token(node, source)
	local row, col, end_row, end_col = node:range()

	local text = vim.treesitter.get_node_text(
		node,
		source
	)

	local kind = node:type()

	return {
		kind = kind,
		text = text,

		row = row,
		col = col,

		end_row = end_row,
		end_col = end_col,

		named = node:named(),

		identifier = M.is_identifier(kind),
		literal = M.is_literal(kind),
	}
end

function M.tokenize(source, options)
	options = options or {}

	if type(source) ~= "string" then
		return nil, "Source must be a string"
	end

	local ok, parser = pcall(
		vim.treesitter.get_string_parser,
		source,
		"go"
	)

	if not ok then
		return nil, tostring(parser)
	end

	local parsed, trees = pcall(function()
		return parser:parse()
	end)

	if not parsed then
		return nil, tostring(trees)
	end

	if not trees or not trees[1] then
		return nil, "Cannot parse Go source"
	end

	local root = trees[1]:root()

	local result = {
		tokens = {},
		blocks = {},
		has_errors = root:has_error(),
	}

	local function emit(node)
		local token = create_token(node, source)

		if token.text == "" then
			return
		end

		table.insert(result.tokens, token)
	end

	local function visit(node)
		if node:missing() then
			return
		end

		local kind = node:type()

		if kind == "comment" then
			if not options.ignore_comments then
				emit(node)
			end

			return
		end

		if M.is_literal(kind) then
			emit(node)
			return
		end

		local first_token = #result.tokens + 1

		if node:child_count() == 0 then
			emit(node)
		else
			for child in node:iter_children() do
				visit(child)
			end
		end

		if block_types[kind] then
			local last_token = #result.tokens

			if last_token >= first_token then
				local row, col, end_row, end_col =
					node:range()

				table.insert(result.blocks, {
					kind = kind,

					first_token = first_token,
					last_token = last_token,

					row = row,
					col = col,

					end_row = end_row,
					end_col = end_col,

					token_count = last_token
						- first_token + 1,
				})
			end
		end
	end

	visit(root)

	table.sort(result.blocks, function(a, b)
		if a.first_token == b.first_token then
			return a.last_token > b.last_token
		end

		return a.first_token < b.first_token
	end)

	return result
end

function M.tokenize_file(path, options)
	local source, err = scanner.read(path)

	if not source then
		return nil, err
	end

	local result, parse_error = M.tokenize(
		source,
		options
	)

	if not result then
		return nil, parse_error
	end

	result.path = path
	result.source = source

	return result
end

return M
