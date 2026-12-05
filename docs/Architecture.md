# Architecture

GoVim is a Go-focused development environment built on top of Neovim.

Version 1 uses Lua for application logic, editor integration, and user interfaces. External Go tools provide language analysis, testing, profiling, and code generation capabilities.

## Architectural Overview

```text
GoVim
├── Editor Integration
├── Core Infrastructure
│   ├── Configuration
│   ├── Execution
│   └── UI Framework
├── Go Development Tools
└── Installation Infrastructure
```

## Repository Structure

```text
GoVim/
├── init.lua
├── lua/
│   ├── core/
│   │   ├── config/
│   │   ├── execution/
│   │   └── ui_v2/
│   └── go_tools/
│       ├── coverage/
│       ├── benchmark/
│       ├── duplicates/
│       ├── statistics/
│       ├── pprof/
│       └── mockgen/
├── lsp/
├── after/
├── scripts/
├── install.sh
├── update.sh
└── uninstall.sh
```

## Core Infrastructure

### Configuration

Provides reusable configuration storage, schemas, validation, defaults, and persistence.

### Execution

Provides shared infrastructure for external processes and execution sessions.

### UI Framework

GoVim includes a custom terminal UI framework that provides:

- Application lifecycle management.
- Component rendering.
- Navigation and event handling.
- Window and layout management.
- Interactive tables and forms.
- Charts and progress indicators.
- Shared settings interfaces.

Development tools use this infrastructure to provide a consistent user experience.

## Development Tools

Each major development tool is implemented as an independent module.

Tool-specific responsibilities include:

- Data collection.
- Parsing and analysis.
- Execution management.
- Configuration.
- Historical storage.
- User interface presentation.

Internal module organization varies between tools.

## External Toolchain

GoVim integrates with the Go toolchain and external development utilities rather than implementing a compiler or language server in Version 1.

## Installation Infrastructure

Installation, updating, and uninstallation are implemented using modular Bash scripts.

Shared infrastructure includes:

- Environment and path resolution.
- Dependency verification.
- Installation state management.
- Operation locking.
- Progress reporting.
- Signal handling.
- Backup and rollback.
- Health checks.

## Future Architecture

Future versions aim to move computationally intensive operations into a native Go engine.

The Lua layer will remain responsible for editor integration and user interface presentation.

The proposed engine will provide shared project indexing, incremental analysis, caching, and reusable semantic information.

See [Roadmap](Roadmap.md) for further details.
