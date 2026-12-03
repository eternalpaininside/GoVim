
local M = {}

local generator = require("go_tools.mockgen.generator")

local function create_fields(options)
    local fields = {
        {
            key = "mode",
            label = "Generation mode",
            values = { "package", "source" },
        },
        {
            key = "destination",
            label = "Destination",
            allow_empty = false,
        },
        {
            key = "package",
            label = "Package name",
            allow_empty = false,
        },
        {
            key = "interface_assertions",
            label = "Interface assertions",
        },
        {
            key = "overwrite",
            label = "Overwrite existing file",
        },
        {
            key = "autosave",
            label = "Autosave",
        },
        {
            key = "auto_open",
            label = "Open generated file",
        },
        {
            key = "auto_format",
            label = "Format generated file",
        },
        {
            key = "build_flags",
            label = "Build flags",
        },
        {
            key = "extra_args",
            label = "Extra arguments",
            kind = "array",
            element_type = "string",
        },
    }

    local values = {}

    for _, field in ipairs(fields) do
        field.default = vim.deepcopy(options[field.key])
        values[field.key] = vim.deepcopy(field.default)
    end

    for _, entry in ipairs(options.entries) do
        local key = "mock_name:" .. entry.name

        fields[#fields + 1] = {
            key = key,
            label = "Mock name: " .. entry.name,
            default = options.mock_names[entry.name],
            allow_empty = false,
        }

        values[key] = options.mock_names[entry.name]
    end

    return fields, values
end

local function apply_values(options, values)
    local result = vim.deepcopy(options)

    for key, value in pairs(values) do
        local name = key:match("^mock_name:(.+)$")

        if name then
            result.mock_names[name] = value
        else
            result[key] = value
        end
    end

    return result
end

function M.components(state, callbacks)
	callbacks.sync_generation()

    local options = state.generation

    if not options then
        return {
            {
                type = "heading",
                text = "NO INTERFACES SELECTED",
            },
            {
                type = "text",
                text = "  Select interfaces before configuring generation.",
                color = "muted",
            },
        }
    end

    local fields, values = create_fields(options)

    local names = {}

    for _, entry in ipairs(options.entries) do
        names[#names + 1] = entry.name
    end

    local components = {
        {
            type = "heading",
            text = "SELECTED INTERFACES",
        },
        {
            type = "segments",
            items = {
                {
                    text = "  Package: ",
                    color = "muted",
                },
                {
                    text = options.entries[1].package,
                    color = "cyan",
                },
                {
                    text = "    Interfaces: ",
                    color = "muted",
                },
                {
                    text = tostring(#names),
                    color = "green",
                },
            },
        },
        { type = "space" },
        {
            type = "text",
            text = "  " .. table.concat(names, ", "),
            color = "cyan",
        },
        { type = "space" },
        { type = "separator" },
        { type = "space" },
    }

    if state.generation_error then
        vim.list_extend(components, {
            {
                type = "heading",
                text = "VALIDATION ERROR",
            },
            {
                type = "text",
                text = "  " .. state.generation_error,
                color = "red",
            },
            { type = "space" },
        })
    end

    components[#components + 1] = {
        type = "form",

        id = "mockgen_configuration:"
            .. tostring(state.generation_revision),

        title = "GENERATION OPTIONS",

        fields = fields,
        values = values,

        submit_label = "Generate",

        on_change = function()
            state.generation_error = nil
            return true
        end,

        on_reset_all = function()
            state.generation_error = nil
            return true
        end,

        on_submit = function(updated, screen)
            local generation = apply_values(
                options,
                updated
            )

            local valid, err = generator.validate(
                generation
            )

            if not valid then
                state.generation_error = err
                screen:render()
                return
            end

            state.generation_error = nil

            callbacks.generate(generation)
        end,
    }

    return components
end

function M.tab(state, callbacks)
    return {
        id = "configuration",
        label = "Configuration",
        navigation = "selectable",

        components = function()
            return M.components(state, callbacks)
        end,

        footer = function()
            return "Enter Edit | r Reset | R Reset all"
                .. " | g Generate | C Settings | q Close"
        end,
    }
end

return M

