local M = {}

local history = require("go_tools.duplicates.storage.history")
local export = require("go_tools.duplicates.storage.export")

local formats = {
    "json",
    "csv",
    "markdown",
}

local categories = {
    "files",
    "packages",
    "groups",
    "occurrences",
}

function M.open(result, filename, done)
    done = done or function() end

    local function write(format, category)
        local extension = format == "markdown"
            and "md"
            or format

        local name = filename
            .. (category and "-" .. category or "")
            .. "." .. extension

        vim.ui.input({
            prompt = "Export path: ",

            default = vim.fs.joinpath(
                result.root,
                name
            ),

            completion = "file",
        }, function(path)
            if not path or vim.trim(path) == "" then
                done(false)
                return
            end

            path = vim.fn.fnamemodify(
                vim.fn.expand(path),
                ":p"
            )

            local function perform(overwrite)
                local called, saved, err = pcall(
                    export.write,
                    result,
                    path,
                    format,
                    {
                        category = category,
                        overwrite = overwrite,
                    }
                )

                if not called then
                    done(false, saved)
                    return
                end

                if not saved then
                    done(false, err)
                    return
                end

                vim.notify(
                    "Exported: " .. path,
                    vim.log.levels.INFO
                )

                done(true)
            end

            if vim.fn.filereadable(path) == 1 then
                vim.ui.select({
                    "Cancel",
                    "Overwrite",
                }, {
                    prompt = "File already exists",
                }, function(choice)
                    if choice == "Overwrite" then
                        perform(true)
                    else
                        done(false)
                    end
                end)
            else
                perform(false)
            end
        end)
    end

    vim.ui.select(formats, {
        prompt = "Export format",
    }, function(format)
        if not format then
            done(false)
            return
        end

        if format == "csv" then
            vim.ui.select(categories, {
                prompt = "CSV category",
            }, function(category)
                if not category then
                    done(false)
                    return
                end

                write(format, category)
            end)
        else
            write(format)
        end
    end)
end

function M.snapshot(root, entry, done)
    local snapshot, err = history.load(
        root,
        entry.id
    )

    if not snapshot then
        done(false, err or "Cannot load snapshot")
        return
    end

    local result = {
        root = root,
        timestamp = snapshot.timestamp,
        git = snapshot.git or {},

        statistics = snapshot.data,
        groups = snapshot.data.groups or {},
    }

    M.open(
        result,
        "duplicates-" .. snapshot.id,
        done
    )
end

return M
