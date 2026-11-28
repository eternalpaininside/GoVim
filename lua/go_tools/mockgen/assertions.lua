local M = {}

local function parse(source)
    local parser = vim.treesitter.get_string_parser(
        source,
        "go"
    )

    return parser:parse()[1]:root()
end

local function text(node, source)
    return vim.treesitter.get_node_text(node, source)
end

local function walk(node, callback)
    callback(node)

    for child in node:iter_children() do
        walk(child, callback)
    end
end

local function field(node, name)
    return node:field(name)[1]
end

local function get_imports(root, source)
    local imports = {}
    local last_import

    walk(root, function(node)
        if node:type() == "import_declaration" then
            last_import = node
        end

        if node:type() ~= "import_spec" then
            return
        end

        local path_node = field(node, "path")

        if not path_node then
            return
        end

        local path = text(path_node, source)

        path = path:sub(2, -2)

        local name_node = field(node, "name")

        imports[path] = {
            path = path,

            alias = name_node
                and text(name_node, source)
                or nil,
        }
    end)

    return imports, last_import
end

local function get_type_parameters(node, source)
    local parameters = field(node, "type_parameters")

    if not parameters then
        return nil, {}
    end

    local names = {}

    for declaration in parameters:iter_children() do
        if declaration:type()
            == "type_parameter_declaration" then

            for _, name in ipairs(
                declaration:field("name")
            ) do
                table.insert(
                    names,
                    text(name, source)
                )
            end
        end
    end

    if #names == 0 then
        error("Cannot resolve generic type parameters")
    end

    return text(parameters, source), names
end

local function get_structs(root, source)
    local structs = {}

    for declaration in root:iter_children() do
        if declaration:type() == "type_declaration" then
            for node in declaration:iter_children() do
                if node:type() == "type_spec" then
                    local name = field(node, "name")
                    local kind = field(node, "type")

                    if name
                        and kind
                        and kind:type() == "struct_type" then

                        local parameters, names =
                            get_type_parameters(
                                node,
                                source
                            )

                        structs[text(name, source)] = {
                            parameters = parameters,
                            names = names,
                        }
                    end
                end
            end
        end
    end

    return structs
end

local function choose_alias(root, source)
    local used = {}

    walk(root, function(node)
        local kind = node:type()

        if kind == "identifier"
            or kind == "type_identifier"
            or kind == "package_identifier" then

            used[text(node, source)] = true
        end
    end)

    local alias = "mocksource"
    local index = 1

    while used[alias] do
        alias = "mocksource" .. index
        index = index + 1
    end

    return alias
end

local function resolve_entries(options)
    if options.mode ~= "source" then
        return options.entries
    end

    local interfaces = require(
        "go_tools.mockgen.interfaces"
    )

    return interfaces.from_file(
        options.entries[1].file
    )
end

local function insert_at(source, offset, content)
    return source:sub(1, offset)
        .. content
        .. source:sub(offset + 1)
end

local function build_assertions(
    entries,
    structs,
    mock_names,
    qualifier
)
    local ordinary = {}
    local generic = {}

    for _, entry in ipairs(entries) do
        local interface_name = entry.name

        local mock_name = mock_names[interface_name]
            or "Mock" .. interface_name

        local structure = structs[mock_name]

        if not structure then
            error(
                "Cannot find generated mock: "
                    .. mock_name
            )
        end

        local interface_type =
            qualifier .. interface_name

        if structure.parameters then
            local arguments = "["
                .. table.concat(structure.names, ", ")
                .. "]"

            table.insert(
                generic,
                table.concat({
                    "func _"
                        .. structure.parameters
                        .. "() {",

                    "    var _ "
                        .. interface_type
                        .. arguments
                        .. " = (*"
                        .. mock_name
                        .. arguments
                        .. ")(nil)",

                    "}",
                }, "\n")
            )
        else
            table.insert(
                ordinary,
                "_ "
                    .. interface_type
                    .. " = (*"
                    .. mock_name
                    .. ")(nil)"
            )
        end
    end

    local blocks = {}

    if #ordinary == 1 then
        table.insert(
            blocks,
            "var " .. ordinary[1]
        )

    elseif #ordinary > 1 then
        table.insert(
            blocks,
            "var (\n    "
                .. table.concat(ordinary, "\n    ")
                .. "\n)"
        )
    end

    vim.list_extend(blocks, generic)

    return table.concat(blocks, "\n\n")
end

function M.apply(source, options, import_path)
    local ok, result = pcall(function()
        local root = parse(source)

        if root:has_error() then
            error("Cannot parse generated Go code")
        end

        local generator = require(
            "go_tools.mockgen.generator"
        )

        local destination =
            generator.resolve_destination(options)

        local first = options.entries[1]

        local same_package =
            vim.fs.dirname(destination)
                == vim.fs.normalize(first.directory)
            and options.package == first.package

        local imports, last_import =
            get_imports(root, source)

        local structs = get_structs(root, source)

        local qualifier = ""
        local new_import

        if not same_package then
            local existing = imports[import_path]

            if existing then
                local alias = existing.alias
                    or first.package

                if alias == "_" or alias == "." then
                    error(
                        "Unsupported source import alias"
                    )
                end

                qualifier = alias .. "."
            else
                local alias = choose_alias(
                    root,
                    source
                )

                qualifier = alias .. "."

                new_import = string.format(
                    'import %s "%s"',
                    alias,
                    import_path
                )
            end
        end

        local entries = resolve_entries(options)

        if #entries == 0 then
            error("No interfaces found for assertions")
        end

        local assertions = build_assertions(
            entries,
            structs,
            options.mock_names,
            qualifier
        )

        local insertion = "\n\n"

        if new_import then
            insertion = insertion
                .. new_import
                .. "\n\n"
        end

        insertion = insertion
            .. "// Compile-time interface assertions.\n"
            .. assertions
            .. "\n"

        local anchor = last_import

        if not anchor then
            for node in root:iter_children() do
                if node:type() == "package_clause" then
                    anchor = node
                    break
                end
            end
        end

        if not anchor then
            error("Cannot find insertion point")
        end

        local _, _, offset = anchor:end_()

        return insert_at(
            source,
            offset,
            insertion
        )
    end)

    if not ok then
        return nil, tostring(result)
    end

    return result
end

return M
