local M = {}

function M.identity(node)
	return table.concat({
		node.kind or "",
		node.file or node.path or "",
		node.name or "",
		tostring(node.row or ""),
		tostring(node.col or ""),
	}, ":")
end

function M.children(node)
	local keys = {
		project = "packages",
		package = "files",
		file = "functions",
	}

	local key = keys[node.kind]

	return key and node[key] or {}
end

function M.report(root, initial)
	return {
		load = function()
			return initial
				or require("coverage").get_statistics(root)
		end,
		can_enter = function(node)
			return node.kind == "packages"
				or node.kind == "file"
		end,

		children = M.children,
		identity = M.identity,
	}
end

function M.history(root)
	return {
		load = function()
			return require("coverage").get_history(root)
		end,

		identity = "id",
	}
end

function M.comparison(result)
	return {
		load = function()
			return result and result.tree
		end,

		children = "children",
		identity = "key",
	}
end

return M
