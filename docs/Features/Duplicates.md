# Duplicate Detection

Duplicate Detection identifies repeated and structurally similar code within a project.

## Detection Types

| Type | Description |
|---|---|
| Exact | Matching code fragments |
| Structural | Fragments with similar normalized structure |
| Similar | Fragments meeting a similarity threshold |

## Features

- Project-wide analysis.
- Duplicate grouping.
- Source location inspection.
- Configurable detection settings.
- Historical snapshots.
- Result comparison and export.

## Getting Started

Open Duplicate Detection:

```text
<leader>dd
```

Configure the analysis, execute detection, and inspect the resulting duplicate groups.

To cancel an active analysis:

```vim
:DuplicateCancel
```

## Interpretation

Detected duplicates are candidates for inspection rather than automatic refactoring instructions.

Groups may overlap, and similar fragments may have intentionally different behavior.

Version 1 uses heuristic analysis. Full semantic equivalence detection is not guaranteed.
