# Imperium: Rome

Build **Portus Aureus**, a Roman colony on the Tyrrhenian coast. Twelve
families need homes and supper. Rome expects grain by the end of autumn.
Run the town in pausable real time across successive years. Each levy earns
a charter to invest in a trading harbor, smiths’ guild or civic forum.

Press **C** to set your founding terms or open the Council. Pick a mandate,
develop the streets, negotiate with neighboring districts and decide which
families can leave the harvest to defend the town. A promoted house can be
a permanent workshop. A supplied street can become a district of villas.

## New in Colonia 0.6

- **Survey a street.** Choose **C → Build → Streets → Curved street**.
  Click an existing road, choose an endpoint 34–136 m away and move the
  cursor to bend the road toward the homes. Adjust depth with **[** and **]**.
  Click to commit. **U** reverses an untouched street and its plots together.
- **Mark a field.** In **Build → Land**, choose **Survey a field**. Mark 3–10
  corners around a convex area of 180–1,100 m². Leave one corner 3–10 m from
  a road. Close the field by clicking its first corner. **U** removes a corner.
- **Choose who serves.** In **Households**, send a partner to help harvest,
  recruit a reserve family or pull a worker from a job. A spear levy needs
  a spear and shield at the yard. Check **Sites** for incoming goods and
  **Defense** for muster time, road access and the stand down order.
- **Decide what follows the levy.** When Rome receives its grain, open
  **Council → Overview**. [Choose a four-day sailing, defend a frontier road
  or supply water to twelve families](docs/civitas.md#after-the-levy).
  Each choice leaves the public works charter available to spend.

[Play the twelve research cases and check feature coverage](docs/civitas.md)

![Choosing the site of Portus Aureus in the Mac build](docs/coast.png)

## Play on Apple Silicon

Open the macOS app from the `ImperiumRome-macOS` artifact on the GitHub
Actions build for this branch. Extract both archives if your browser leaves
a second zip. The build is ad hoc signed for local use. It has no Apple
notarization.

To run from source, install standard [Godot 4.8](https://godotengine.org/download/macos/),
import `project.godot` and press Play. To build the app, install the matching
macOS export template, create a `build` directory and choose **Project → Export → macOS**.
The project starts on an unsettled coast. Use **Load saved town** to resume
an earlier colony.

## Founding a settlement

Scout the coast before placing the camp. The three location buttons move the
camera. Pick any valid patch of land by clicking it, then choose **Found colony**.
The supply yard, a crossroad and the road exit come with the camp. Pick a site
near the sandy northern shore for fishing or settle inland for shorter ore routes.

| Difficulty | Timber | Meals | First levy | Consecutive nights with missed meals before abandonment |
| --- | ---: | ---: | ---: | ---: |
| Settler | 110 | 264 | 8 | Unlimited |
| Magistrate | 76 | 216 | 16 | 6 |
| Frontier | 58 | 156 | 28 | 3 |

## The first year

1. **Choose your food supply.** Place a wheat field, granary, mill and oven
   beside connected roads. Fishing needs a wharf on the sand with road
   access. On Frontier, send out fishing boats early and assign a third
   driver. The opening pantry only covers thirteen suppers.
2. **House the founders.** Build six houses for twelve families. Free
   households build and the yard provides cart drivers. Select a site to
   change staffing, inspect stock or follow a delivery. Woodcutters bring
   in timber when your reserves run low.
3. **Bring in the crop.** Keep four households on the field for days
   13–18. Carts move grain to storage and the mill, flour to the oven,
   and bread and fish to the pantry. Each family eats once at dusk.
4. **Authorize the levy.** Surplus grain must arrive by dusk on day 36.
   Store 12 additional sacks for sowing. When the levy arrives the game
   pauses and awards one charter. Spend it now or carry it into spring.

## Beyond the levy

**Council → Build** adds 37 plans to the original toolbar. Staff a macellum
near the yard and a well near your first street. Select a house and open
**Manage site** to inspect food groups and missing services after dusk.
Use **Supplies** to choose an item, then set its trade policy. **Overview**
shows the current mandate, additional requests from Rome and approaching raids.
Completing your mandate lets you keep playing or found a successor town.

Press **M** to inspect the region. Use **Survey** to send a free household
to a question mark. Outcrops inside the marked radius become identified when
the party returns. Extend roads to the new sites. A quarry cuts stone and a
mine extracts copper, tin, gold or iron ore. A smith combines one copper and
one tin into a bronze tool. Carts carry stone, tools and gold to the yard.

| Public work | Requirements in addition to a charter | Benefit |
| --- | --- | --- |
| Trading harbor | 8 timber, 8 stone, 24 fish landed over time, coastal site | Double fishing yield. Sell part of each new landing for gold. |
| Smiths’ guild | 8 timber, 6 stone, 4 tools | Faster carts and twice the tools per batch |
| Civic forum | Both previous works, 12 timber, 16 stone, 8 tools and 6 gold | Four new households. Expand housing and food production. |

After day 48, use the winter report to continue. The next spring uses your
seed. A shortfall halves the harvest cap. The levy rises by four sacks each
year to a maximum of 64. Buildings, stores, charters and active trips persist.

A day takes a minute at 1×. At 12× a full year takes four minutes of running time.

| Action | Input |
| --- | --- |
| Select a site, place a building or choose each end of a road | Left click |
| Cancel tool or selection | Right click or Esc |
| Inspect region / show site and deposit names | M / L |
| Undo the most recent unsupplied plan | U |
| Council or selected site / walk at street level | C / V |
| Pause or resume / choose speed | Space / 1, 3 or on-screen 12× |
| Move | WASD, arrow keys, middle drag or two-finger scroll |
| Orbit / zoom | Q and E / wheel or pinch |
| Return to the harbor view | Home or Fn + Left on a Mac keyboard |
| Hide the interface / open the guide | Tab / H |
| Save / load | F5 / F9 or the on-screen buttons |

The Guide also offers restart, the latest autumn checkpoint and 3D resolution
limits of 1280 × 720, 1600 × 900 and 1920 × 1080. The default is 1600 × 900.
Council → Record has larger type, reduced motion and separate ambience and
effects levels. Saves use `user://civitas.json` and
`user://civitas-autumn.json`. Return to autumn checks the colony, year and day 25.
Each slot keeps its last valid save as a `.bak` file. The game can recover it
if the latest save is damaged. When the manual slot and backup are absent,
Load checks `user://frontier.json`, then `user://colony.json`. Saving a migrated
town writes the 0.6 format. Keep a separate copy if you use older builds.

## Tests and measurement

On macOS the executable is usually `/Applications/Godot.app/Contents/MacOS/Godot`.
With it on your path as `godot`, run the following commands from the project root.

```sh
python3 tools/check_colony.py
godot --headless --path . --import
godot --headless --path . --script res://tools/balance/run_colony.gd
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/colony_playthrough.gd
godot --headless --path . --script res://tests/colonia_playthrough.gd
```

Both playthroughs send mouse events through the actual scene. The first checks
the winter report. The second surveys a street and field, enlists a family and
chooses an obligation. Neither writes player saves.
For a repeatable Metal run, unpack the export into `build/` and use

```sh
/usr/bin/time -l "build/Imperium- Rome.app/Contents/MacOS/Imperium- Rome" --resolution 1600x900 --disable-vsync -- --benchmark-colony
```

The benchmark starts in summer with eleven new lots, 12 households and 3×
simulation. It warms up for 90 frames, moves the camera between street and
regional views for 3,600 frames, prints frame times and simulation ticks, then quits.
Replace `--benchmark-colony` with `--benchmark-civitas` to run a synthetic
200-household district with 149 sites and the same camera sweep at 3×.
Use `--benchmark-edits` for the 12× sweep with 20 road changes. The
[balance tool](tools/balance/README.md) compares the same opening across difficulties.

## Project map

- [Council data and recipes](data/civitas.json), [commands](src/sim/civitas.gd), [district services](src/sim/districts.gd), [production](src/sim/colony_supply.gd), [province](src/sim/province.gd) and [Council UI](src/ui/council.gd)
- [Rules and building data](data/colony.json), [simulation](src/sim/colony.gd) and [road routing](src/sim/roads.gd)
- [Parcels](src/sim/vicus.gd), [local freight](src/sim/logistics.gd), [militia](src/sim/levy.gd), [annual obligations](src/sim/frontier.gd) and [sound effects](src/ui/soundscape.gd)
- [Game controls](src/ui/colony_game.gd), [dashboard](src/ui/colony_hud.gd), [landscape](src/ui/colony_view.gd) and [architectural kit](src/ui/roman_kit.gd)
- [Design and longer-term scope](docs/design.md), [concept art](docs/harbor-gate.png) and [research notes](docs/field-notes.md)
- [The last sailing](docs/harbor-gate.html) is the original browser exercise behind the Port obligation.

The earlier 4X code and regression tests remain in the repository. Only
the colony scene, its dependencies and its data ship in the Mac app.
