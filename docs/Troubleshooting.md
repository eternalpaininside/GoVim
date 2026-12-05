# Troubleshooting

## GoVim Command Not Found

Ensure the launcher directory is included in your PATH:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Restart your shell after updating its configuration.

## Installation Failure

Inspect the installation log:

```bash
tail -n 100 ~/.local/state/govim/install.log
```

Verify system dependencies and required versions:

```bash
nvim --version
go version
```

## Startup Errors

Inside GoVim:

```vim
:messages
```

Run the Neovim health check:

```vim
:checkhealth
```

## Language Server Issues

Verify that the Go language server is installed:

```bash
gopls version
```

Inspect active language server clients:

```vim
:lua print(vim.inspect(vim.lsp.get_clients()))
```

## Mock Generation Failure

Check that mockgen is available:

```bash
mockgen -version
```

Ensure the target project compiles and uses a compatible Go toolchain.

## Unexpected Coverage Results

Check whether package-wide or cross-package coverage is enabled.

Different coverage scopes may produce different results.

## Update Failure

The updater attempts to restore the previous installation when an error occurs during configuration replacement or subsequent update stages.

If rollback fails, preserve the available backup and inspect the update log before attempting another operation.

## Reporting Issues

When reporting an issue, include:

- Operating system and architecture.
- Neovim version.
- Go version.
- Steps to reproduce.
- Relevant error messages.
- Expected and actual behavior.

Do not include credentials or confidential project information in public issue reports.
