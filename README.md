# Imperium: Rome

A single-player, turn-based strategy game. You are Rome, one city-state in
central Italy in 509 BC, and you try to build the Roman empire.

The design is in [docs/design.md](docs/design.md).

## Run it

1. Install [Godot 4.8](https://godotengine.org/download/macos/) (standard
   build, not .NET).
2. Open Godot, choose Import, and select `project.godot` in this folder.
3. Press Play.

## Run the tests

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
```

On macOS the binary is usually
`/Applications/Godot.app/Contents/MacOS/Godot`.

## Layout

| Path | Contents |
| --- | --- |
| `src/sim/` | Game rules. No nodes, rendering or input. |
| `src/ui/` | Scenes and scripts that show the state and send commands. |
| `data/` | Content: units, buildings, trees, great people, events. |
| `tests/` | Headless tests, one `test_*.gd` file per subject. |
| `docs/` | Design documents. |
