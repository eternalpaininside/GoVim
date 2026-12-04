local M = {}

function M.parse(source, language)
	local marks = {}

	if not source or source == "" then
		return marks
	end

	local ok, err = pcall(function()
		local parser = vim.treesitter.get_string_parser(
			source,
			language
		)

		local query = vim.treesitter.query.get(
			language,
			"highlights"
		)

		if not query then
			return
		end

		local trees = parser:parse()

		for _, tree in ipairs(trees) do
			local root = tree:root()

			for id, node, metadata in query:iter_captures(
				root,
				source,
				0,
				-1
			) do
				local capture = query.captures[id]

				local sr, sc, er, ec = node:range()

				local capture_metadata =
					metadata and metadata[id] or {}

				if capture_metadata.range then
					sr, sc, er, ec = unpack(
						capture_metadata.range
					)
				end

				marks[#marks + 1] = {
					start_row = sr,
					start_col = sc,

					end_row = er,
					end_col = ec,

					group = "@"
						.. capture
						.. "."
						.. language,

					priority = tonumber(
						capture_metadata.priority
						or (metadata and metadata.priority)
					) or 100,
				}
			end
		end
	end)

	if not ok then
		return {}, tostring(err)
	end

	return marks
end

return M
