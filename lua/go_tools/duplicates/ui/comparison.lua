local M = {}

local ui = require("go_tools.duplicates.ui")


local function notify(message, level)
	vim.notify(
		tostring(message),
		level or vim.log.levels.INFO,
		{
			title = "Duplicate Comparison",
		}
	)
end

local function read_fragment(root, occurrence)
	local path = occurrence.path
		or vim.fs.joinpath(
			root,
			occurrence.relative_path
		)

	local ok, lines = pcall(
		vim.fn.readfile,
		path
	)

	if not ok then
		return nil, "Cannot read file: " .. path
	end

	local first, last =
		ui.occurrence_lines(occurrence)

	if first < 1
		or last < first
		or last > #lines then
		return nil,
			"Source has changed. Refresh analysis."
	end

	local fragment = {}

	for index = first, last do
		table.insert(fragment, lines[index])
	end

	return {
		path = path,

		relative_path =
			occurrence.relative_path or path,

		first = first,
		last = last,

		lines = fragment,
		occurrence = occurrence,
	}
end

local function occurrence_label(occurrence)
	return string.format(
		"%s · %s tokens",
		ui.location(occurrence),
		ui.number(occurrence.token_count)
	)
end

local function choose_occurrence(
	group,
	excluded,
	prompt,
	complete
)
	local candidates = {}

	for index, occurrence in ipairs(
		group.occurrences
	) do
		if occurrence ~= excluded then
			table.insert(candidates, {
				index = index,
				occurrence = occurrence,
			})
		end
	end

	if #candidates == 1 then
		complete(candidates[1].occurrence)
		return
	end

	require("core.ui").select({ items = candidates, options = {
		prompt = prompt,

		format_item = function(item)
			return string.format(
				"%02d · %s",
				item.index,
				occurrence_label(
					item.occurrence
				)
			)
		end,
	}, on_select = function(choice)
		if choice then
			complete(choice.occurrence)
		end
	end })
end

function M.select_pair(group, selected, complete)
	local occurrences = group.occurrences or {}

	if #occurrences < 2 then
		notify(
			"At least two occurrences are required",
			vim.log.levels.WARN
		)

		return
	end

	if selected then
		choose_occurrence(
			group,
			selected,
			"Select occurrence to compare",
			function(right)
				complete(selected, right)
			end
		)

		return
	end

	if #occurrences == 2 then
		complete(
			occurrences[1],
			occurrences[2]
		)

		return
	end

	choose_occurrence(
		group,
		nil,
		"Select left occurrence",
		function(left)
			choose_occurrence(
				group,
				left,
				"Select right occurrence",
				function(right)
					complete(left, right)
				end
			)
		end
	)
end

function M.open(root, group, left_occurrence, right_occurrence, callbacks)
    callbacks = callbacks or {}
    local left, left_error = read_fragment(root, left_occurrence)
    local right, right_error = read_fragment(root, right_occurrence)
    if not left or not right then notify(left_error or right_error, vim.log.levels.ERROR); return end
    return require("core.ui").diff({ left = left, right = right, filetype = "go",
        on_source = function(fragment, row, col)
            if callbacks.open_source then
                local occurrence = vim.deepcopy(fragment.occurrence)
                occurrence.row, occurrence.col = row - 1, col
                callbacks.open_source(occurrence)
            end
        end,
        on_pair = function(complete)
            if #group.occurrences <= 2 then
                notify("This group contains only two occurrences", vim.log.levels.INFO)
                return
            end
            M.select_pair(group, nil, function(a, b)
                local first, first_error = read_fragment(root, a)
                local second, second_error = read_fragment(root, b)
                if not first or not second then notify(first_error or second_error, vim.log.levels.ERROR); return end
                complete(first, second)
            end)
        end,
    })
end

function M.compare(
	root,
	group,
	selected,
	callbacks
)
	M.select_pair(
		group,
		selected,
		function(left, right)
			M.open(
				root,
				group,
				left,
				right,
				callbacks
			)
		end
	)
end

return M
