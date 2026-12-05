# Mock Generator

Mock Generator provides an interactive workflow for discovering Go interfaces and generating mocks.

## Features

- Project interface discovery.
- Standard library interface discovery.
- Dependency interface discovery.
- Interface declaration preview.
- Multiple interface selection.
- Configurable output strategies.
- Generation validation.
- Execution status reporting.

## Quick Generation

Place the cursor on a supported interface and press:

```text
<leader>gm
```

## Interactive Generation

Open Mock Generator with `<leader>gM`.

1. Select an interface source.
2. Browse packages and interfaces.
3. Select the required interfaces.
4. Configure generation options.
5. Execute generation.
6. Inspect the results.

## Output Strategies

| Strategy | Description |
|---|---|
| Automatic | Select an appropriate output location |
| Same package | Generate mocks in the original package |
| External test package | Generate mocks in a separate test package |
| Centralized | Store mocks in a dedicated directory |

## Validation

Mock Generator attempts to prevent invalid output, incompatible package placement, conflicting declarations, and unsafe file replacement.

Generated output is verified before being committed to its destination.

## Requirements

Mock Generator uses `mockgen` from Uber's GoMock project.

Generated mocks may require the corresponding GoMock dependency in the target project.

## Known Limitations

Generic type constraints are not ordinary runtime interfaces and may not be suitable for mock generation.

Some generated recorder methods may trigger Go vet standard-method signature warnings. This behavior can originate from the upstream mock generator.

Full semantic interface analysis is planned for future versions.
