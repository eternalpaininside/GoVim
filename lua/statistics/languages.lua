local M = {}

M.extensions = {
    go = "Go",
    lua = "Lua",
    py = "Python",
    js = "JavaScript",
    jsx = "JavaScript",
    ts = "TypeScript",
    tsx = "TypeScript",
    sql = "SQL",
    html = "HTML",
    css = "CSS",
    scss = "SCSS",
    json = "JSON",
    yaml = "YAML",
    yml = "YAML",
    toml = "TOML",
    xml = "XML",
    md = "Markdown",
    rst = "reStructuredText",
    txt = "Text",
    sh = "Shell",
    bash = "Shell",
    zsh = "Shell",
    c = "C",
    h = "C",
    cpp = "C++",
    cc = "C++",
    hpp = "C++",
    rs = "Rust",
    java = "Java",
    kt = "Kotlin",
    swift = "Swift",
    rb = "Ruby",
    php = "PHP",
    cs = "C#",
    proto = "Protocol Buffers",
    graphql = "GraphQL",
    mod = "Go Module",
    sum = "Go Checksums",
    conf = "Configuration",
    ini = "INI",
}

M.filenames = {
    Makefile = "Makefile",
    makefile = "Makefile",
    Dockerfile = "Dockerfile",
    ["go.mod"] = "Go Module",
    ["go.sum"] = "Go Checksums",
    ["go.work"] = "Go Workspace",
    ["go.work.sum"] = "Go Checksums",
    [".gitignore"] = "Git Ignore",
    [".dockerignore"] = "Docker Ignore",
    [".editorconfig"] = "EditorConfig",
    [".env"] = "Environment",
    LICENSE = "Text",
    README = "Text",
}

M.parsers = {
    Go = "go",
    Lua = "lua",
    Python = "python",
    JavaScript = "javascript",
    TypeScript = "typescript",
    SQL = "sql",
    HTML = "html",
    CSS = "css",
    SCSS = "scss",
    JSON = "json",
    YAML = "yaml",
    TOML = "toml",
    XML = "xml",
    Markdown = "markdown",
    Shell = "bash",
    C = "c",
    ["C++"] = "cpp",
    Rust = "rust",
    Java = "java",
    Kotlin = "kotlin",
    Swift = "swift",
    Ruby = "ruby",
    PHP = "php",
    ["C#"] = "c_sharp",
    ["Protocol Buffers"] = "proto",
    GraphQL = "graphql",
    Makefile = "make",
    Dockerfile = "dockerfile",
    ["Go Module"] = "gomod",
}

M.documentation = {
    Markdown = true,
    reStructuredText = true,
    Text = true,
}

M.configuration = {
    JSON = true,
    YAML = true,
    TOML = true,
    XML = true,
    INI = true,
    Configuration = true,
    Environment = true,
    ["Git Ignore"] = true,
    ["Docker Ignore"] = true,
    EditorConfig = true,
    ["Go Module"] = true,
    ["Go Checksums"] = true,
    ["Go Workspace"] = true,
}

M.colors = {
    Go = "#00ADD8",
    Lua = "#7aa2f7",
    Python = "#e0af68",
    JavaScript = "#f7df1e",
    TypeScript = "#3178c6",
    SQL = "#bb9af7",
    HTML = "#e34c26",
    CSS = "#563d7c",
    Rust = "#dea584",
    C = "#a9b1d6",
    ["C++"] = "#f34b7d",
    YAML = "#f7768e",
    JSON = "#9ece6a",
    Markdown = "#c0caf5",
    Shell = "#89e051",
}

function M.detect(path)
    local filename = vim.fs.basename(path)

    if M.filenames[filename] then
        return M.filenames[filename]
    end

    if filename:match("^Dockerfile%.") then
        return "Dockerfile"
    end

    local extension = filename:match("%.([^%.]+)$")

    if not extension then
        return nil
    end

    return M.extensions[extension:lower()]
end

function M.get_parser(language, path)
    if path:match("%.tsx$") then
        return "tsx"
    end

    return M.parsers[language]
end

function M.get_color(language)
    return M.colors[language] or "#565f89"
end

function M.is_documentation(language)
    return M.documentation[language] == true
end

function M.is_configuration(language)
    return M.configuration[language] == true
end

return M
