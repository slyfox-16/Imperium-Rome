# Imperium: Rome

Build **Portus Aureus**, a Roman colony on the Tyrrhenian coast. Twelve
families need homes and supper. Rome expects grain by the end of autumn.
Run the town in pausable real time through the first winter.

![Opening view of Portus Aureus captured in the macOS build](docs/portus-aureus.png)

## Play on Apple Silicon

Open the macOS app from the `ImperiumRome-macOS` artifact on the GitHub
Actions build for this branch. Extract both archives if your browser leaves
a second zip. The build is ad hoc signed for local use. It has no Apple
notarization.

To run from source, install standard [Godot 4.8](https://godotengine.org/download/macos/),
import `project.godot` and press Play. To build the app, install the matching
macOS export template, create a `build` directory and choose **Project → Export → macOS**.
The project launches directly into the colony. Older campaign saves remain separate.

## The first year

1. **Plan while paused.** Choose Granary, Mill and Oven on the bottom bar.
   Click beside an existing road where the preview turns green. Keep the
   route from the field through the workshops to the forum short. Site Names
   shows what is already built.
2. **Add four houses.** Two starting courtyards already shelter four
   families. Each new one houses two more. Timber is finite. Use Undo Plan
   before the yard reserves a cartload.
3. **Press Space.** Two drivers haul timber and free households build.
   Select a foundation to prioritize it. Select a workplace to change its
   crew. The mill and oven each hire a family on completion if labor permits.
4. **Keep the field staffed.** Four families can gather 144 sacks on days
   13–18. The pantry lasts 16 days. Grain must reach the granary, mill and
   oven before bread can make it back to the forum. Only bread in the forum
   counts at supper. Follow a cart from the supply yard if deliveries stall.
5. **Authorize the levy.** Carts deliver surplus grain to the inland exit.
   Get 12 sacks there by dusk on day 36. The granary protects 12 more for
   seed. Finish day 48 with everyone housed and no missed meals. The winter
   report lets you retry from the latest autumn checkpoint.

A day takes a minute at 1×. At 12× a full year takes four minutes of running time.

| Action | Input |
| --- | --- |
| Select a site, place a building or choose each end of a road | Left click |
| Cancel tool or selection | Right click or Esc |
| Undo last unsupplied plan / toggle site names | U / L |
| Pause or resume / choose speed | Space / 1, 3 or on-screen 12× |
| Move | WASD, arrow keys, middle drag or two-finger scroll |
| Orbit / zoom | Q and E / wheel or pinch |
| Return to the harbor view | Home or Fn + Left on a Mac keyboard |
| Hide the interface / open the guide | Tab / H |
| Save / load | F5 / F9 or the on-screen buttons |

The Guide also offers restart, the latest autumn checkpoint and 3D resolution
limits of 1280 × 720, 1600 × 900 and 1920 × 1080. The default is 1600 × 900.
Text scales separately. Saves use `user://colony.json` and
`user://colony-autumn.json`. A new autumn replaces the previous checkpoint.

## Tests and measurement

On macOS the executable is usually `/Applications/Godot.app/Contents/MacOS/Godot`.
With it on your path as `godot`, run the following commands from the project root.

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/colony_playthrough.gd
```

The playthrough sends mouse events through the actual scene, advances the
clock, checks the winter report and restarts. It leaves player saves alone.
For a repeatable Metal run, unpack the export into `build/` and use

```sh
/usr/bin/time -l "build/Imperium- Rome.app/Contents/MacOS/Imperium- Rome" --resolution 1600x900 --disable-vsync -- --benchmark-colony
```

The benchmark starts in summer with seven new lots, 12 households and 3×
simulation. It warms up for 90 frames, moves the camera between street and
overview for 3,600 frames, prints frame times and simulation ticks, then quits.

## Project map

- [Rules and building data](data/colony.json), [simulation](src/sim/colony.gd) and [road routing](src/sim/roads.gd)
- [Game controls](src/ui/colony_game.gd), [dashboard](src/ui/colony_hud.gd), [landscape](src/ui/colony_view.gd) and [architectural kit](src/ui/roman_kit.gd)
- [Design and longer-term scope](docs/design.md), [concept art](docs/harbor-gate.png) and [research notes](docs/field-notes.md)
- [The last sailing](docs/harbor-gate.html) is a separate browser exercise for future harbor logistics.

The earlier 4X code and regression tests remain in the repository. Only
the colony scene, its dependencies and its data ship in the Mac app.
