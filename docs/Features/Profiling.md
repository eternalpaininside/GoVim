# Profiling

GoVim integrates Go profiling capabilities into an interactive terminal interface.

## Features

- Benchmark profiling.
- CPU profile analysis.
- Memory profile analysis.
- Function-level metrics.
- Source code inspection.
- Raw profiling output.
- Historical profile management.

## Getting Started

1. Open a Go benchmark.
2. Press `<leader>bp` to start profiling.
3. Inspect the generated profile.
4. Navigate between overview, functions, source, and raw output.

## Keybindings

| Key | Action |
|---|---|
| `<leader>bp` | Profile benchmark |
| `<leader>bO` | Open Profiler |
| `<leader>bH` | Profile history |
| `<leader>bP` | Profiling settings |
| `<leader>bX` | Delete project profiles |

## Interpretation

CPU profiles identify where execution time is spent.

Memory profiles help identify allocation behavior and memory-intensive functions.

Profiling introduces measurement overhead. Results should be interpreted in the context of the selected workload.

## Limitations

Version 1 primarily focuses on benchmark-based profiling.

Extended profiling workflows for ordinary programs and interactive pprof commands are planned for future versions.
