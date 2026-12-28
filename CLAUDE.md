# Imperium: Rome

Godot 4.8, GDScript. Design reference: `docs/design.md`. Update it in the same
change as any rule it describes.

## Rules for code

- `src/sim/` is pure rules: no `Node`, no rendering, no input, no autoloads.
  It must run headless. `src/ui/` reads state and sends commands, and never
  changes state directly.
- Colony state lives in `src/sim/colony.gd` and must round-trip through
  `to_dict()` / `from_dict()`. Keep saves separate from the legacy campaign.
- Colony buildings, founding stock and initial survey live in `data/colony.json`.
- Include new game dependencies in the macOS resource list in `export_presets.cfg`.
- Randomness in rules uses a seeded generator stored in the state.
- Use `preload` with a const for cross-script references in `src/sim/` and
  `tests/`, not `class_name`, so scripts load without an import step.
- Every rule in `src/sim/` gets a test in `tests/test_*.gd` extending
  `tests/test_case.gd`.
- Years are negative for BC. There is no year 0.

## Commands

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/colony_playthrough.gd
```

## Content boundaries

Manor Lords is the reference for colony mechanics. Use original code, art,
audio, maps, interface, and balancing data. Colony art can use original
modeled assets and materials alongside procedural meshes.
