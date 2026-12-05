# Benchmark

The Benchmark tool provides integrated execution and analysis of Go benchmarks.

## Features

- Individual and project benchmark execution.
- Benchmark generation.
- Execution progress and output.
- Performance scaling analysis.
- Statistical analysis.
- Historical results.
- Benchmark comparison using benchstat.

## Metrics

| Metric | Meaning |
|---|---|
| ns/op | Execution time per operation |
| B/op | Allocated bytes per operation |
| allocs/op | Allocations per operation |
| Standard deviation | Variation between measurements |
| CV | Relative measurement variability |

## Getting Started

- `<leader>br` — Run benchmark.
- `<leader>ba` — Run all benchmarks.
- `<leader>bb` — Open Benchmark.
- `<leader>bc` — Compare results.
- `<leader>bh` — Open history.
- `<leader>bC` — Open settings.

## Performance Scaling

Performance scaling analysis helps evaluate benchmark behavior across different CPU configurations.

## Statistical Analysis

Repeated benchmark executions provide more meaningful statistical results than individual measurements.

Comparisons should use equivalent hardware, workloads, and execution conditions.

A single benchmark run is not sufficient to establish measurement variability.
