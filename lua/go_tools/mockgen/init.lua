local M = {}

local interfaces = require("go_tools.mockgen.interfaces")
local generator = require("go_tools.mockgen.generator")
local view = require("go_tools.mockgen.view")

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, {
        title = "Mock Generator",
    })
end

local function open_file(path, source_win)
    if source_win
        and vim.api.nvim_win_is_valid(source_win) then

        vim.api.nvim_set_current_win(source_win)
    end

    vim.cmd.edit(vim.fn.fnameescape(path))
end

local function execute(options, close, source_win)
    local valid, err = generator.validate(options)

    if not valid then
        notify(err, vim.log.levels.WARN)
        return
    end

    local function start()
        close()

        notify("Generating mocks...")

        generator.generate(options, function(path, error_message)
            if not path then
                notify(
                    error_message,
                    vim.log.levels.ERROR
                )

                return
            end

            notify(
                "Mock generated:\n"
                    .. vim.fn.fnamemodify(path, ":~")
            )

            if options.auto_open then
                open_file(path, source_win)
            end
        end)
    end

    local destination =
        generator.resolve_destination(options)

    if options.overwrite
        and vim.uv.fs_lstat(destination) then

        require("core.ui").select({ items = {
            "Cancel",
            "Overwrite",
        }, options = {
            prompt = "Overwrite existing mock?",
        }, on_select = function(choice)
            if choice == "Overwrite" then
                start()
            end
        end })
    else
        start()
    end
end

local function open_options(options, source_win)
    view.open(options, function(updated, close)
        execute(updated, close, source_win)
    end)
end

local function open_entries(entries, source_win)
    if #entries == 0 then
        return
    end

    local first = entries[1]

    for _, entry in ipairs(entries) do
        if entry.directory ~= first.directory
            or entry.package ~= first.package then

            notify(
                "Select interfaces from one Go package",
                vim.log.levels.WARN
            )

            return
        end
    end

    local options = generator.create_options(entries)

    open_options(options, source_win)
end

function M.generate()
    local source_win = vim.api.nvim_get_current_win()

    local entry = interfaces.under_cursor()

    if not entry then
        notify(
            "No Go interface under cursor",
            vim.log.levels.WARN
        )

        return
    end

    open_entries({ entry }, source_win)
end

function M.select()
    local source_win = vim.api.nvim_get_current_win()

    local path = vim.api.nvim_buf_get_name(0)

    if path == "" then
        path = vim.fn.getcwd()
    end

    local root = interfaces.get_root(path)

    if not root then
        notify(
            "Go module not found",
            vim.log.levels.WARN
        )

        return
    end

    notify("Searching Go interfaces...")

    interfaces.scan(root, function(entries, err)
        if not entries then
            notify(err, vim.log.levels.ERROR)
            return
        end

        if #entries == 0 then
            notify(
                "No Go interfaces found",
                vim.log.levels.WARN
            )

            return
        end

        local items = {}

        for index, entry in ipairs(entries) do
            local relative = entry.file

            if relative:sub(1, #root + 1)
                == root .. "/" then

                relative = relative:sub(#root + 2)
            end

            table.insert(
                items,
                string.format(
                    "%d\t%s.%s    %s:%d",
                    index,
                    entry.package,
                    entry.name,
                    relative,
                    entry.row + 1
                )
            )
        end

        require("fzf-lua").fzf_exec(items, {
            prompt = "Mock interfaces> ",

            winopts = {
                height = 0.65,
                width = 0.85,
            },

            fzf_opts = {
                ["--multi"] = true,
                ["--delimiter"] = "\t",
                ["--with-nth"] = "2..",
                ["--header"] =
                    "Tab: select | Enter: generate",
            },

            actions = {
                ["default"] = function(selected)
                    local result = {}

                    for _, line in ipairs(selected or {}) do
                        local index = tonumber(
                            line:match("^(%d+)\t")
                        )

                        if index and entries[index] then
                            table.insert(
                                result,
                                entries[index]
                            )
                        end
                    end

                    open_entries(result, source_win)
                end,
            },
        })
    end)
end

function M.regenerate()
    local source_win = vim.api.nvim_get_current_win()

    local path = vim.api.nvim_buf_get_name(0)

    if path == "" then
        notify(
            "Open a generated mock file",
            vim.log.levels.WARN
        )

        return
    end

    local metadata = generator.get_metadata(path)

    if not metadata
        or metadata.version ~= 1
        or type(metadata.options) ~= "table" then

        notify(
            "No generation metadata found for this file",
            vim.log.levels.WARN
        )

        return
    end

    local options = vim.deepcopy(metadata.options)

    options.destination = path
    options.overwrite = true

    open_options(options, source_win)
end

function M.configure()
    require("go_tools.mockgen.config_view").open()
end

return M
