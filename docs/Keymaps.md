# Keymaps

The default leader key is `Space`.

Keybindings are case-sensitive. Uppercase and lowercase keys may perform different actions.

## General

| Key | Action |
|---|---|
| `<leader>h` | Open dashboard |
| `<leader>e` | Sidebar file explorer |
| `<leader>E` | Fullscreen file explorer |
| `<leader>t` | Toggle terminal |
| `<leader>T` | Fullscreen terminal |
| `<leader>x` | Close current buffer |
| `<leader>c` | Open configuration directory |
| `<leader>r` | Open Go SDK |
| `<leader>o` | File outline |
| `<leader>i` | Toggle inlay hints |
| `<leader>yh` | Register history |
| `Tab` | Next buffer |
| `Shift+Tab` | Previous buffer |
| `Shift+L` | Next bufferline entry |
| `Shift+H` | Previous bufferline entry |
| `Esc` | Close floating window or clear search highlighting |

## Formatting and Editing

| Key | Action |
|---|---|
| `<leader>fo` | LSP formatting |
| `<leader>vf` | Format using Conform |
| `<leader>sr` | Search and replace |
| `<leader>xt` | Search TODO comments |
| `gS` | Split syntax node |
| `gJ` | Join syntax node |
| `gM` | Toggle syntax node |
| `<leader>sn` | Swap with next parameter |
| `<leader>sp` | Swap with previous parameter |

## Language Server

| Key | Action |
|---|---|
| `gd` | Go to definition |
| `gD` | Go to declaration |
| `gi` | Go to implementation |
| `gr` | Find references |
| `gy` | Go to type definition |
| `K` | Hover documentation |
| `<leader>rn` | Rename symbol |
| `<leader>ca` | Code actions |
| `<leader>ci` | Incoming calls |
| `<leader>co` | Outgoing calls |
| `<leader>cl` | Run code lens |

## Git

| Key | Action |
|---|---|
| `<leader>gd` | Open Git diff |
| `<leader>gc` | Close Git diff |
| `<leader>gh` | File history |
| `<leader>gp` | Preview hunk |
| `<leader>gb` | Git blame |
| `<leader>gr` | Reset hunk |
| `]g` | Next Git change |
| `[g` | Previous Git change |

## Testing

| Key | Action |
|---|---|
| `<leader>tt` | Run nearest test |
| `<leader>tf` | Run file tests |
| `<leader>ta` | Run project tests |
| `<leader>ts` | Test summary |
| `<leader>to` | Test output |

## Go Code Generation

| Key | Action |
|---|---|
| `<leader>gn` | Generate constructor |
| `<leader>gi` | Implement interface |
| `<leader>gt` | Generate test for current function |
| `<leader>gT` | Generate tests for entire file |
| `<leader>gs` | Switch between source and test file |
| `<leader>gm` | Quick mock generation |
| `<leader>gM` | Open Mock Generator |
| `<leader>gC` | Mock Generator settings |
| `<leader>ur` | Refresh usages |
| `<leader>uc` | Clear usages |

## Coverage

| Key | Action |
|---|---|
| `<leader>vc` | Run project coverage |
| `<leader>vp` | Run package coverage |
| `<leader>vs` | Coverage statistics |
| `<leader>vv` | Toggle highlighting |
| `<leader>vm` | Select display mode |
| `<leader>vx` | Clear coverage |
| `<leader>vS` | Save snapshot |
| `<leader>vl` | Restore latest snapshot |
| `<leader>vC` | Coverage settings |
| `]u` / `[u` | Next / previous uncovered block |
| `]U` / `[U` | Next / previous project uncovered block |

## Benchmark

| Key | Action |
|---|---|
| `<leader>br` | Run benchmark |
| `<leader>ba` | Run all benchmarks |
| `<leader>bg` | Generate benchmark |
| `<leader>bb` | Open Benchmark |
| `<leader>bc` | Compare benchmarks |
| `<leader>bh` | Benchmark history |
| `<leader>bC` | Benchmark settings |

## Profiling

| Key | Action |
|---|---|
| `<leader>bp` | Profile benchmark |
| `<leader>bO` | Open Go Profiler |
| `<leader>bH` | Profiling history |
| `<leader>bP` | Profiling settings |
| `<leader>bX` | Delete all project profiles |

## Project Statistics

| Key | Action |
|---|---|
| `<leader>ps` | Open Project Statistics |
| `<leader>pr` | Refresh statistics |
| `<leader>ph` | Statistics history |
| `<leader>pc` | Compare snapshots |
| `<leader>pS` | Save snapshot |
| `<leader>pe` | Export statistics |
| `<leader>pC` | Statistics settings |

## Duplicate Detection

| Key | Action |
|---|---|
| `<leader>dd` | Open Duplicate Detection |
| `:DuplicateCancel` | Cancel analysis |

## Folding

| Key | Action |
|---|---|
| `zR` | Open all folds |
| `zM` | Close all folds |
| `zp` | Preview folded code |

## Tree-sitter Text Objects

| Outer | Inner | Object |
|---|---|---|
| `af` | `if` | Function |
| `aa` | `ia` | Parameter |
| `al` | `il` | Loop |
| `ai` | `ii` | Conditional |
| `ac` | `ic` | Class |

Use `]f`, `]a`, `]l`, `]i`, and `]c` to navigate forward between corresponding syntax objects.

Use `[f`, `[a`, `[l`, `[i`, and `[c` to navigate backward.

## Database

| Key | Action |
|---|---|
| `<leader>db` | Toggle database explorer |

Individual applications and plugins may provide additional context-specific keybindings.
