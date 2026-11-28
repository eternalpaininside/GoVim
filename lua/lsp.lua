
local goroot = vim.fn.trim(
    vim.fn.system("go env GOROOT")
)

vim.lsp.config("gopls", {
    cmd = { "gopls" },

    filetypes = {
        "go",
        "gomod",
        "gowork",
    },

    root_dir = function(bufnr, on_dir)
        local filename = vim.api.nvim_buf_get_name(bufnr)

        local root = vim.fs.root(bufnr, {
            "go.work",
            "go.mod",
            ".git",
        })

        if root then
            on_dir(root)
            return
        end

        if filename:sub(1, #goroot + 1) == goroot .. "/" then
            on_dir(goroot)
        end
    end,

    settings = {
        gopls = {
            gofumpt = true,
            staticcheck = true,

            hints = {
                assignVariableTypes = true,
                compositeLiteralTypes = true,
                constantValues = true,
                functionTypeParameters = true,
                parameterNames = true,
                rangeVariableTypes = true,
            },
        },
    },
})

vim.lsp.config("rust-analyzer", {
    settings = {
        ["rust-analyzer"] = {
            inlayHints = {
                typeHints = { enable = true },
                parameterHints = { enable = true },
                chainingHints = { enable = true },
            },
        },
    },
})

vim.lsp.enable({
    "rust-analyzer",
    "lua_ls",
    "gopls",
})

vim.diagnostic.enable(true)
vim.lsp.inlay_hint.enable(true)
