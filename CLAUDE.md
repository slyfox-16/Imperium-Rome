# Imperium: Rome

Godot 4.8, GDScript. Design reference: `docs/design.md`. Update it in the same
change as any rule it describes.

## Rules for code

- `src/sim/` is pure rules: no `Node`, no rendering, no input, no autoloads.
  It must run headless. `src/ui/` reads state and sends commands, and never
  changes state directly.
- All campaign state lives in `GameState` and must round-trip through
  `to_dict()` / `from_dict()`.
- Content (units, buildings, trees, great people, deities, events) goes in
  `data/`, not in code.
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
```

## Content boundaries

Mechanics and ideas from Civilization VI, Total War: Rome II and Divide et
Impera are fine. Do not add art, audio, map files or data tables taken from
them. All art is generated in code for this project.
