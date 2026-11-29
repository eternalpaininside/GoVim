local M = {}

function M.read(path)
    local ok, result = pcall(function()
        local content = table.concat(
            vim.fn.readfile(path),
            "\n"
        )

        return vim.json.decode(content)
    end)

    if not ok or type(result) ~= "table" then
        return nil, "Cannot read JSON: " .. path
    end

    return result
end

function M.write(path, data)
    local temporary = path
        .. ".tmp-"
        .. tostring(vim.uv.os_getpid())

    local ok, err = pcall(function()
        vim.fn.mkdir(
            vim.fs.dirname(path),
            "p"
        )

        local encoded = vim.json.encode(data)

        if vim.fn.writefile(
            { encoded },
            temporary
        ) ~= 0 then
            error("Cannot write JSON: " .. temporary)
        end

        local renamed, rename_error =
            vim.uv.fs_rename(temporary, path)

        if not renamed then
            error(rename_error or "Cannot replace file")
        end
    end)

    if not ok then
        pcall(vim.fn.delete, temporary)

        return nil, tostring(err)
    end

    return true
end

function M.exists(path)
    return vim.fn.filereadable(path) == 1
end

return M
