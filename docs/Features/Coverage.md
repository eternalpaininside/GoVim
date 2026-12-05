# Coverage

The Coverage tool provides integrated Go test coverage analysis.

## Features

- Project and package coverage execution.
- Source code coverage highlighting.
- Package and file statistics.
- Navigation between uncovered blocks.
- Historical snapshots.
- Coverage comparison.
- Configurable execution and display options.

## Getting Started

1. Open a Go project.
2. Run project coverage with `<leader>vc`.
3. Open coverage statistics with `<leader>vs`.
4. Toggle source highlighting with `<leader>vv`.

## Configuration

Open settings with `<leader>vC`.

Available options include coverage mode, timeout, race detection, build tags, package coverage, highlighting, thresholds, sorting, and history management.

## Coverage Interpretation

Coverage measures executed statements rather than test quality.

Coverage results may differ from standard package-level Go coverage when cross-package coverage is enabled.

## History

Use `<leader>vS` to save a snapshot and `<leader>vl` to restore the latest snapshot.

Historical results can be inspected and compared through the Coverage interface.

See [Keymaps](../Keymaps.md) for all shortcuts.
