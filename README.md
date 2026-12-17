# Imperium: Rome

A single-player, turn-based strategy game. You are Rome, one city-state in
central Italy in 509 BC, and you try to build the Roman empire.

The design is in [docs/design.md](docs/design.md).

## Run it

1. Install [Godot 4.8](https://godotengine.org/download/macos/) (standard
   build, not .NET).
2. Open Godot, choose Import, and select `project.godot` in this folder.
3. Press Play.

## Controls

| Action | Input |
| --- | --- |
| Move the camera | W A S D or arrow keys, or drag with the middle mouse button, or a two-finger scroll |
| Rotate | Q and E |
| Zoom | Mouse wheel or pinch |
| Select a tile, army or city | Left-click |
| Move the selected army | Right-click a tile. Untick units first to split the army. |
| Attack | Right-click an enemy army next to yours, or farther off to march on it. You must be at war. |
| War, peace and alliance | Select another people's land or army and use the buttons in the panel. |
| End the turn | Enter |
| Save and load | F5 and F9 |
| Clear the selection | Escape |

Hover over a number in the top bar or the city panel to see where it comes
from.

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
