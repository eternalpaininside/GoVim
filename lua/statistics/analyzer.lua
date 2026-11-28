local M = {}

local languages = require("go_tools.statistics.languages")

M.version = 1

local function walk(node, callback)
    if callback(node) == false then
        return
    end

    for child in node:iter_children() do
        walk(child, callback)
    end
end

local function node_text(node, source)
    if not node then
        return ""
    end

    return vim.treesitter.get_node_text(node, source)
end

local function field(node, name)
    return node:field(name)[1]
end

local function split_lines(source)
    if source == "" then
        return {}
    end

    local lines = vim.split(source, "\n", {
        plain = true,
    })

    if source:sub(-1) == "\n" then
        table.remove(lines)
    end

    return lines
end

local function get_complexity(node)
    local complexity = 1

    walk(node, function(child)
        local kind = child:type()

        if child ~= node and kind == "func_literal" then
            return false
        end

        if kind == "if_statement"
            or kind == "for_statement"
            or kind == "expression_case"
            or kind == "type_case"
            or kind == "communication_case"
            or kind == "&&"
            or kind == "||" then

            complexity = complexity + 1
        end
    end)

    return complexity
end

local function get_length(node)
    local first, _, last, col = node:range()

    if col == 0 and last > first then
        last = last - 1
    end

    return last - first + 1
end

local function mark_comments(root, lines)
    local ranges = {}

    walk(root, function(node)
        local kind = node:type()

        if kind:find("comment", 1, true) then
            local sr, sc, er, ec = node:range()

            for row = sr, er do
                local line = lines[row + 1]

                if line then
                    ranges[row + 1] = ranges[row + 1] or {}

                    table.insert(ranges[row + 1], {
                        first = row == sr and sc or 0,
                        last = row == er and ec or #line,
                    })
                end
            end

            return false
        end
    end)

    return ranges
end

local function classify_lines(result, lines, comments)
    for row, line in ipairs(lines) do
        if not line:find("%S") then
            result.blank = result.blank + 1
        elseif comments[row] then
            local ranges = comments[row]

            table.sort(ranges, function(a, b)
                return a.first > b.first
            end)

            local remaining = line

            for _, range in ipairs(ranges) do
                remaining = remaining:sub(1, range.first)
                    .. remaining:sub(range.last + 1)
            end

            if remaining:find("%S") then
                result.code = result.code + 1
            else
                result.comments = result.comments + 1
            end
        else
            result.code = result.code + 1
        end
    end
end

local function add_symbol(result, node, source, kind, name)
    local row, col = node:start()

    local symbol = {
        name = name or node_text(field(node, "name"), source),
        kind = kind,
        row = row + 1,
        col = col,
        length = get_length(node),
    }

    table.insert(result.symbols, symbol)

    return symbol
end

local function count_names(node)
    return #node:field("name")
end

local function analyze_go(result, root, source)
    walk(root, function(node)
        local kind = node:type()

        if kind == "package_clause" then
            result.package = node_text(
                node:named_child(0),
                source
            )

        elseif kind == "function_declaration"
            or kind == "method_declaration" then

            local name = node_text(
                field(node, "name"),
                source
            )

            local category = kind == "method_declaration"
                and "method"
                or "function"

            if category == "method" then
                result.methods = result.methods + 1
            else
                result.functions = result.functions + 1

                if result.is_test then
                    if name:match("^Test[^a-z]")
                        or name == "Test" then
                        result.tests = result.tests + 1
                        category = "test"
                    elseif name:match("^Benchmark[^a-z]")
                        or name == "Benchmark" then
                        result.benchmarks =
                            result.benchmarks + 1
                        category = "benchmark"
                    elseif name:match("^Fuzz[^a-z]")
                        or name == "Fuzz" then
                        result.fuzz_tests =
                            result.fuzz_tests + 1
                        category = "fuzz"
                    end
                end
            end

            local symbol = add_symbol(
                result, node, source, category, name
            )

            symbol.complexity = get_complexity(node)

            result.complexity =
                result.complexity + symbol.complexity

            result.function_lines =
                result.function_lines + symbol.length

            result.max_complexity = math.max(
                result.max_complexity,
                symbol.complexity
            )

            result.max_function_length = math.max(
                result.max_function_length,
                symbol.length
            )

            return false

        elseif kind == "type_spec"
            or kind == "type_alias" then

            local type_node = field(node, "type")
            local type_kind = type_node
                and type_node:type()

            local category = "type"

            if type_kind == "struct_type" then
                result.structs = result.structs + 1
                category = "struct"
            elseif type_kind == "interface_type" then
                result.interfaces = result.interfaces + 1
                category = "interface"
            else
                result.types = result.types + 1
            end

            add_symbol(result, node, source, category)

            return false

        elseif kind == "const_spec" then
            result.constants =
                result.constants + count_names(node)

        elseif kind == "var_spec" then
            result.variables =
                result.variables + count_names(node)
        end
    end)
end

function M.analyze(path, source, language)
    local lines = split_lines(source)

    local result = {
        path = path,
        language = language,
        size = #source,

        lines = #lines,
        code = 0,
        comments = 0,
        blank = 0,

        functions = 0,
        methods = 0,
        structs = 0,
        interfaces = 0,
        types = 0,
        constants = 0,
        variables = 0,

        tests = 0,
        benchmarks = 0,
        fuzz_tests = 0,

        complexity = 0,
        max_complexity = 0,
        function_lines = 0,
        max_function_length = 0,

        symbols = {},

        is_test = language == "Go"
            and path:match("_test%.go$") ~= nil,

        generated = source:match(
            "^// Code generated .- DO NOT EDIT%."
        ) ~= nil,

        parsed = false,
    }

    -- Generated marker may appear after build tags.
    if language == "Go" then
        for _, line in ipairs(lines) do
            if line:match("^// Code generated .- DO NOT EDIT%.$") then
                result.generated = true
                break
            end

            if line:match("^%s*package%s+") then
                break
            end
        end
    end

    local parser_name = languages.get_parser(
        language, path
    )

    local root

    if parser_name then
        local ok, parsed = pcall(function()
            local parser =
                vim.treesitter.get_string_parser(
                    source, parser_name
                )

            return parser:parse()[1]:root()
        end)

        if ok then
            root = parsed
            result.parsed = not root:has_error()
        end
    end

    local comments = root
        and mark_comments(root, lines)
        or {}

    classify_lines(result, lines, comments)

    if root and language == "Go" then
        analyze_go(result, root, source)
    end

    return result
end

return M
