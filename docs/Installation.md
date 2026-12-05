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

## Minimum Versions

| Dependency | Minimum version |
|---|---|
| Neovim | 0.12.0 |
| Go | 1.27.0 |

These versions represent the current installer compatibility requirements.

## Platform Support

| Platform | Status |
|---|---|
| macOS | Tested |
| Linux | Experimental |
| Windows | Not supported |

On macOS, the installer can install missing system dependencies through Homebrew.

On Linux, system dependencies must be installed manually before running the installer.

## Updating

Close all running GoVim instances before updating.

From the original repository directory:

```bash
git pull
./update.sh
```

The updater performs the following operations:

1. Verifies the existing installation.
2. Creates a backup of the current configuration, plugins, and parsers.
3. Replaces the configuration.
4. Reinstalls plugins and Tree-sitter parsers.
5. Performs a health check.
6. Removes outdated completed backups.

The updater preserves application data, persistent state, and the launcher.

If an update fails after backup creation and configuration replacement begins, GoVim attempts to restore the previous installation automatically.

## Backup Management

Update backups are stored under:

```text
~/.local/state/govim/backups/
```

GoVim retains the current completed backup and up to two previous completed backups.

Incomplete backups are not removed automatically.

## Uninstalling

Standard uninstallation:

```bash
./uninstall.sh
```

This removes the configuration, application cache, and launcher while preserving application data and persistent state.

### Complete Removal

```bash
./uninstall.sh --purge
```

This also removes application data, settings, history, logs, and backups.

Back up any important data before performing a complete removal.

System dependencies and globally installed Go tools are not removed.

## Known Limitations

Recovery from forced process termination, system shutdown, corrupted backups, and interrupted filesystem operations is not fully supported.

See [TODO.md](../TODO.md) for planned reliability improvements.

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
