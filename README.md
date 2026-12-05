# GoVim

**A Golang-focused development environment built on Neovim.**

GoVim combines the speed and flexibility of Neovim with integrated Go development tools, project analytics, and a custom terminal user interface.

Its goal is to provide a lightweight, keyboard-driven alternative to traditional IDEs without sacrificing advanced development capabilities.

## Features

### Development Environment

- Language Server Protocol integration
- Intelligent code completion
- Tree-sitter syntax highlighting
- Code navigation and diagnostics
- Integrated testing
- Git integration
- File exploration and fuzzy search
- Code formatting and linting
- Integrated terminal

### Built-in Go Tools

| Tool | Description |
|---|---|
| Coverage | Test coverage analysis, source highlighting, historical snapshots, and comparisons |
| Benchmark | Benchmark execution, statistical analysis, performance scaling, and result comparison |
| Profiling | CPU and memory profiling, function analysis, and source inspection |
| Duplicate Detection | Exact, structural, and similar code duplicate detection |
| Project Statistics | Source code metrics, language distribution, and project history |
| Mock Generator | Interface discovery, mock generation, configuration, and validation |

### Custom User Interface

GoVim provides its own terminal UI framework designed for interactive development tools.

- Tab-based applications
- Interactive tables and forms
- Charts and statistical visualizations
- Progress indicators
- Split-panel layouts
- Integrated settings
- Keyboard-driven navigation

## Installation

Clone the repository:

```bash
git clone https://github.com/eternalpaininside/GoVim.git
cd GoVim
```

Run the installer:

```bash
./install.sh
```

Launch GoVim:

```bash
govim
```

GoVim uses a separate Neovim application namespace and does not require replacing your existing Neovim configuration.

## Updating

From the repository directory:

```bash
./update.sh
```

## Uninstalling

```bash
./uninstall.sh
```

## Architecture

GoVim is currently implemented in Lua and uses Neovim as its editor foundation.

Its architecture separates editor configuration, development tools, execution infrastructure, configuration management, and UI components.

```text
GoVim
├── Neovim Integration
├── Core
│   ├── Configuration
│   ├── Execution
│   └── UI Framework
└── Go Tools
    ├── Coverage
    ├── Benchmark
    ├── Profiling
    ├── Duplicate Detection
    ├── Project Statistics
    └── Mock Generator
```

## Project Status

GoVim is under active development.

The initial version focuses on establishing a stable development environment, integrated Go tooling, and a reusable terminal UI framework.

Future development will focus on:

- A native analysis engine written in Go
- Shared project indexing
- Incremental code analysis
- Improved performance and resource efficiency
- Advanced project intelligence
- Semantic code generation and refactoring
- Experimental language server integration

## Documentation

### Getting Started

- [Installation](docs/Installation.md)
- [Configuration](docs/Configuration.md)
- [Keymaps](docs/Keymaps.md)
- [Troubleshooting](docs/Troubleshooting.md)

### Development Tools

- [Coverage](docs/Features/Coverage.md)
- [Benchmark](docs/Features/Benchmark.md)
- [Profiling](docs/Features/Profiling.md)
- [Duplicate Detection](docs/Features/Duplicates.md)
- [Project Statistics](docs/Features/Statistics.md)
- [Mock Generator](docs/Features/Mockgen.md)

### Project Development

- [Architecture](docs/Architecture.md)
- [Roadmap](docs/Roadmap.md)
- [Changelog](CHANGELOG.md)
- [Technical Debt](TODO.md)

## License

See [LICENSE](LICENSE) for details.
