local M = {}

local query = vim.treesitter.query.parse("go", [[
    (type_spec
        name: (type_identifier) @name
        type: (interface_type) @interface
    ) @declaration
]])

function M.get_root(path)
    local root = vim.fs.root(path, "go.mod")

    if not root then
        return nil
    end

    return vim.uv.fs_realpath(root) or root
end

local function get_package_name(tree, source)
    for node in tree:root():iter_children() do
        if node:type() == "package_clause" then
            for child in node:iter_children() do
                if child:type() == "package_identifier" then
                    return vim.treesitter.get_node_text(
                        child,
                        source
                    )
                end
            end
        end
    end
end

local function collect(tree, source, path)
    local result = {}

    local package_name = get_package_name(tree, source)

    if not package_name then
        return result
    end

    local root = M.get_root(path)

    if not root then
        return result
    end

    for _, match in query:iter_matches(
        tree:root(),
        source,
        0,
        -1,
        { all = true }
    ) do
        local entry = {
            file = path,
            directory = vim.fs.dirname(path),
            root = root,
            package = package_name,
            methods = 0,
        }

        for id, nodes in pairs(match) do
            local node = nodes[1]
            local capture = query.captures[id]

            if capture == "name" then
                entry.name =
                    vim.treesitter.get_node_text(
                        node,
                        source
                    )

            elseif capture == "declaration" then
                local sr, sc, er, ec = node:range()

                entry.row = sr
                entry.col = sc
                entry.end_row = er
                entry.end_col = ec

            elseif capture == "interface" then
                for child in node:iter_children() do
                    if child:type() == "method_elem" then
                        entry.methods = entry.methods + 1
                    end
                end
            end
        end

        if entry.name then
            table.insert(result, entry)
        end
    end

    return result
end

function M.from_buffer(buf)
    buf = buf or vim.api.nvim_get_current_buf()

    if vim.bo[buf].filetype ~= "go" then
        return {}
    end

    local path = vim.api.nvim_buf_get_name(buf)

    if path == "" then
        return {}
    end

    local ok, result = pcall(function()
        local parser = vim.treesitter.get_parser(buf, "go")
        local tree = parser:parse()[1]

        return collect(tree, buf, path)
    end)

    return ok and result or {}
end

function M.from_file(path)
    local buf = vim.fn.bufnr(path)

    if buf ~= -1 and vim.api.nvim_buf_is_loaded(buf) then
        return M.from_buffer(buf)
    end

    local file = io.open(path, "rb")

    if not file then
        return {}
    end

    local source = file:read("*a")

    file:close()

    local ok, result = pcall(function()
        local parser = vim.treesitter.get_string_parser(
            source,
            "go"
        )

        local tree = parser:parse()[1]

        return collect(tree, source, path)
    end)

    return ok and result or {}
end

function M.under_cursor()
    local cursor = vim.api.nvim_win_get_cursor(0)

    local row = cursor[1] - 1
    local col = cursor[2]

    for _, entry in ipairs(M.from_buffer()) do
        local after_start =
            row > entry.row
            or (row == entry.row and col >= entry.col)

        local before_end =
            row < entry.end_row
            or (
                row == entry.end_row
                and col < entry.end_col
            )

        if after_start and before_end then
            return entry
        end
    end
end

function M.scan(root, callback)
    if vim.fn.executable("rg") ~= 1 then
        callback(nil, "ripgrep is not installed")
        return
    end

    vim.system({
        "rg",
        "--files",
        "--null",
        "-g", "*.go",
        "-g", "!*_test.go",
        "-g", "!vendor/**",
        "-g", "!**/vendor/**",
    }, {
        cwd = root,
        text = false,
    }, function(process)
        vim.schedule(function()
            if process.code ~= 0 and process.code ~= 1 then
                callback(nil, process.stderr)
                return
            end

            local files = vim.split(
                process.stdout or "",
                "\0",
                { plain = true, trimempty = true }
            )

            local result = {}
            local position = 1

            local function step()
                local last = math.min(
                    position + 24,
                    #files
                )

                for i = position, last do
                    local path = vim.fs.joinpath(
                        root,
                        files[i]
                    )

                    if M.get_root(path) == root then
                        vim.list_extend(
                            result,
                            M.from_file(path)
                        )
                    end
                end

                position = last + 1

                if position <= #files then
                    vim.schedule(step)
                    return
                end

                table.sort(result, function(a, b)
                    if a.directory == b.directory then
                        return a.name < b.name
                    end

                    return a.directory < b.directory
                end)

                callback(result)
            end

            step()
        end)
    end)
end

return M
