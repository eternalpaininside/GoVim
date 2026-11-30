local M = {}

local function occurrence_node(group, occurrence, index)
    return {
        id = string.format(
            "occurrence:%s:%s:%d",
            group.id,
            occurrence.path,
            index
        ),

        kind = "occurrence",

		name = string.format(
			"%s:%d",
			occurrence.relative_path or occurrence.path,
			(occurrence.row or 0) + 1
		),
        path = occurrence.path,

        group = group,
        occurrence = occurrence,

        row = occurrence.row,
        col = occurrence.col,

        token_count = occurrence.token_count,
        line_count = occurrence.line_count,
        similarity = group.average_similarity,
        duplicate_kind = group.kind,
    }
end

function M.build(result)
    local stats = result.statistics

    local groups = {}
    local files = {}
    local packages = {}

    local occurrence_index = {}
    local package_index = {}

    for _, group in ipairs(result.groups or {}) do
        local children = {}

        for index, occurrence in ipairs(group.occurrences) do
            local node = occurrence_node(group, occurrence, index)

            children[#children + 1] = node

            local path = occurrence.path

            occurrence_index[path] = occurrence_index[path] or {}
            table.insert(occurrence_index[path], node)
        end

        groups[#groups + 1] = {
            id = "group:" .. group.id,
            kind = "group",

            name = string.format("#%03d", group.id),

            group = group,
            duplicate_kind = group.kind,

            token_count = group.max_tokens,
            occurrence_count = group.occurrence_count,
            similarity = group.average_similarity,

            children = children,
        }
    end

    for _, file in ipairs(stats.files or {}) do
        local children = occurrence_index[file.path] or {}

        table.sort(children, function(a, b)
            if a.row ~= b.row then
                return a.row < b.row
            end

            return a.col < b.col
        end)

        local node = vim.tbl_extend("force", {}, file, {
            id = "file:" .. file.path,
            kind = "file",

            name = file.relative_path or file.path,
            children = children,
        })

        files[#files + 1] = node

        local package = file.package
            or vim.fs.dirname(node.name)
            or "."

        package_index[package] = package_index[package] or {}
        table.insert(package_index[package], node)
    end

    for _, package in ipairs(stats.packages or {}) do
        packages[#packages + 1] = vim.tbl_extend(
            "force",
            {},
            package,
            {
                id = "package:" .. package.name,
                kind = "package",
                children = package_index[package.name] or {},
            }
        )
    end

    return {
        groups = {
            id = "groups",
            kind = "groups",
            name = "Groups",
            children = groups,
        },

        files = {
            id = "files",
            kind = "files",
            name = "Files",
            children = files,
        },

        packages = {
            id = "packages",
            kind = "packages",
            name = "Packages",
            children = packages,
        },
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

            return M.build(current)[tab]
        end,

        children = "children",
        identity = "id",

        can_enter = function(node)
            return node.children ~= nil
        end,
    }
end

return M
