# Installation

This guide describes how to install and launch GoVim.

## System Requirements

GoVim requires the following system dependencies:

| Dependency | Purpose |
|---|---|
| Neovim | Core editor |
| Go | Go development toolchain |
| Git | Version control and plugin installation |
| ripgrep | Fast text search |
| fzf | Fuzzy finding |
| curl | Dependency downloads |
| tar | Archive extraction |
| unzip | Archive extraction |
| C compiler | Native compilation |
| tree-sitter | Syntax parser generation |
| jq | JSON processing |

## Installation

Clone the GoVim repository:

```bash
git clone https://github.com/eternalpaininside/GoVim.git
cd GoVim
```

Run the installer:

```bash
bash install.sh
```

The installer handles:

- System dependency verification.
- Go and Neovim version compatibility checks.
- Go development tool installation.
- GoVim configuration installation.
- Neovim plugin installation.
- Tree-sitter parser installation.
- Language tooling installation.
- Launcher creation.

## Configuration Isolation

GoVim uses a separate Neovim application namespace:

```bash
NVIM_APPNAME=govim
```

This allows GoVim to coexist with an existing Neovim configuration.

By default, GoVim uses the following directories:

| Directory | Purpose |
|---|---|
| `~/.config/govim` | Configuration |
| `~/.local/share/govim` | Plugins and application data |
| `~/.local/state/govim` | Persistent state and logs |
| `~/.cache/govim` | Cache |
| `~/.local/bin/govim` | Launcher |

GoVim respects the corresponding XDG environment variables.

## Launching GoVim

Start GoVim:

```bash
govim
```

Open a project:

```bash
govim .
```

Open a specific file:

```bash
govim main.go
```

If the launcher is not found, make sure that `~/.local/bin` is included in your `PATH`.

## Troubleshooting

If installation fails, inspect the installation log:

```bash
cat ~/.local/state/govim/install.log
```

For additional information, see [Troubleshooting](Troubleshooting.md).

## Next Steps

- [Configuration](Configuration.md)
- [Keymaps](Keymaps.md)
- [Architecture](Architecture.md)
