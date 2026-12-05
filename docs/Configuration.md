# Configuration

GoVim separates editor configuration from individual development tool settings.

## Editor Configuration

The main configuration is located in:

```text
~/.config/govim/
```

| File | Responsibility |
|---|---|
| `init.lua` | Application initialization |
| `lua/config.lua` | Editor options |
| `lua/keymap.lua` | Global keybindings |
| `lua/plugins.lua` | Plugin configuration |
| `lua/lsp.lua` | Language server integration |
| `lua/autocmd.lua` | Automatic editor events |
| `lsp/` | Language server configurations |
| `after/` | Runtime extensions |

## Default Editor Settings

| Setting | Default |
|---|---|
| Leader key | Space |
| Color scheme | Tokyo Night |
| Line numbers | Absolute and relative |
| Tab width | 4 |
| Indentation width | 4 |
| Color column | 120 |
| Clipboard | System clipboard |
| Persistent undo | Enabled |
| Smart case search | Enabled |
| Cursor line | Enabled |
| Scroll offset | 8 |
| Folding | Enabled |

## Development Tool Settings

Most built-in Go tools provide interactive settings interfaces.

| Tool | Shortcut |
|---|---|
| Coverage | `<leader>vC` |
| Benchmark | `<leader>bC` |
| Profiling | `<leader>bP` |
| Project Statistics | `<leader>pC` |
| Mock Generator | `<leader>gC` |

Duplicate Detection settings are available through its application interface.

## Settings Navigation

The shared settings interface supports:

- Automatic category selection.
- Keyboard navigation.
- Interactive option editing.
- Configuration validation.
- Individual setting reset.
- Category reset.
- Full configuration reset.
- Automatic saving.

## Persistent Settings

Tool settings and historical results are stored separately from the editor configuration.

This allows application data to survive configuration updates and standard uninstallation.

## Customization

Users can modify the installed Lua configuration directly.

However, updates replace the installed configuration. Keep a separate copy of custom modifications before updating GoVim.
