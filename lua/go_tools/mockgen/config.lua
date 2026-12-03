
local config = require("core.config")

local schema = {
    {
        key = "directory",
        label = "Destination directory",
        kind = "string",
        default = "mocks",
    },
    {
        key = "suffix",
        label = "Filename suffix",
        kind = "string",
        default = "_mock_test.go",
    },
    {
        key = "prefix",
        label = "Mock name prefix",
        kind = "string",
        default = "Mock",
    },
    {
        key = "package",
        label = "Package name",
        kind = "string",
        default = "mocks",
    },
    {
        key = "mode",
        label = "Generation mode",
        kind = "enum",
        values = { "package", "source" },
        default = "package",
    },
    {
        key = "auto_open",
        label = "Auto open",
        kind = "boolean",
        default = true,
    },
    {
        key = "auto_format",
        label = "Auto format",
        kind = "boolean",
        default = true,
    },
    {
        key = "overwrite",
        label = "Overwrite",
        kind = "boolean",
        default = false,
    },
    {
        key = "autosave",
        label = "Autosave",
        kind = "boolean",
        default = true,
    },
    {
        key = "build_flags",
        label = "Build flags",
        kind = "string",
        default = "",
    },
    {
        key = "extra_args",
        label = "Extra arguments",
        kind = "array",
        default = {},
        element = {
            kind = "string",
            allow_empty = false,
            forbidden = { "\0" },
        },
    },
    {
        key = "interface_assertions",
        label = "Interface assertions",
        kind = "boolean",
        default = false,
    },
}

for _, item in ipairs(schema) do
    if item.kind == "string" then
        item.forbidden = { "\0", "\n" }
    end
end

return config.new({
    title = "Mock Generator",

    directory = vim.fs.joinpath(
        vim.fn.stdpath("data"),
        "mockgen"
    ),

    schema = schema,
})
