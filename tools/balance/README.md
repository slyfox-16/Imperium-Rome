# Colony balance

Run the first year once per difficulty with a fixed camp, buildings and staffing.
The report counts missed meals, housing, grain delivered, seed left and the
outcome. It never reads or writes a save. Use the same opening to compare difficulty settings.

```sh
godot --headless --path . --script res://tools/balance/run_colony.gd
```

## Archived 4X balance games

Plays whole games with every power run by the computer, Rome included, and
prints a report in Markdown.

```sh
godot --headless --path . --script res://tools/balance/run_games.gd -- --games=5 --turns=400
```

| Option | Default | Meaning |
|---|---|---|
| `--games` | 3 | How many games, on consecutive seeds |
| `--turns` | 400 | Turns in each game (four turns are a year) |
| `--seed` | 1 | Seed of the first game |
| `--scenario` | the 509 BC world | Path of another scenario file |
| `--out` | none | Also write the report to this file |

A game of the whole world takes about 0.3 seconds a turn, so 400 turns is
about two minutes a game.

## What the report shows

- **Pacing**: the year reached, time per turn, wars begun, wars running at
  once, powers left and the largest city.
- **Economy**: the median treasury and the median number of tree nodes
  known, with Rome's beside them.
- **Powers**: cities held at the end by each of the watched powers, and how
  often each collapsed. Powers that appear later (the successor kingdoms,
  Parthia) show 0 until their year.

## Findings so far (December 2026, two games of 400 turns)

- Treasuries pile up: the median power holds about 12,000 wealth after a
  century. The computer has nothing to spend wealth on beyond upkeep.
- Cities grow large: the largest reaches 23 citizens in a century, even
  after growth was slowed.
- Research is fast: the median power knows 32 of 56 nodes after a century,
  even after later nodes were made 3 to 15 times dearer.
- Persia holds its 50 cities untouched. About 30% of the small powers are
  gone after a century.
- Rome played by the computer stays small (2 to 3 cities).
