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
	if type(node) ~= "table" then
		return {}
	end

	return node.packages
		or node.files
		or node.functions
		or {}
end

function M.report(root, initial)
	return {
		load = function()
			return initial
				or require("go_tools.coverage").get_statistics(root)
		end,
		can_enter = function(node)
			return type(node) == "table"
				and (
					type(node.packages) == "table"
					or type(node.files) == "table"
					or type(node.functions) == "table"
				)
		end,

		children = M.children,
		identity = M.identity,
	}
end

function M.history(root)
	return {
		load = function()
			return require("go_tools.coverage").get_history(root)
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
