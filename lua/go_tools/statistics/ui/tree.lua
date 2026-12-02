local M = {}

local function symbol_node(file, symbol, index)
	return {
		id = string.format(
			"symbol:%s:%d:%d:%d",
			file.path,
			symbol.row or 0,
			symbol.col or 0,
			index
		),

		kind = "symbol",
		name = symbol.name,
		declaration = symbol.kind,

		path = file.path,
		row = symbol.row,
		col = symbol.col,

		complexity = symbol.complexity,
		length = symbol.length,
	}
end

local function file_node(file, nested)
	local children = {}

	for index, symbol in ipairs(file.symbols or {}) do
		children[#children + 1] = symbol_node(
			file,
			symbol,
			index
		)
	end

	return vim.tbl_extend("force", {}, file, {
		id = "file:" .. file.path,
		kind = "file",

		name = nested
			and vim.fs.basename(file.path)
			or file.path,

		children = children,
	})
end

local function package_node(package)
	local children = {}

	for _, file in ipairs(package.entries or {}) do
		children[#children + 1] = file_node(
			file,
			true
		)
	end

	return vim.tbl_extend("force", {}, package, {
		id = "package:"
			.. package.path
			.. ":"
			.. package.name,

		kind = "package",

		name = package.path
			.. " (" .. package.name .. ")",

		children = children,
	})
end

function M.build(result, tab)
	local children = {}

	if tab == "packages" then
		for _, package in ipairs(result.packages or {}) do
			children[#children + 1] = package_node(
				package
			)
		end
	elseif tab == "files" then
		for _, file in ipairs(result.files or {}) do
			children[#children + 1] = file_node(
				file,
				false
			)
		end
	end

	return {
		id = tab,
		kind = tab,

		name = tab == "packages"
			and "Packages"
			or "Files",

		children = children,
	}
end

function M.provider(result, tab)
	return {
		load = function()
			local current = type(result) == "function"
				and result()
				or result

			if not current then
				return nil
			end

			return M.build(current, tab)
		end,

		children = "children",
		identity = "id",

		can_enter = function(node)
			return #(node.children or {}) > 0
		end,
	}
end

return M
