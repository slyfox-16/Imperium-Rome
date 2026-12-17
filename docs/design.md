# Imperium: Rome — game design

This document is the reference for what the game is and how its systems work.
Numbers marked *(tune)* are starting values to adjust in playtests. Change this
document in the same pull request as any change to the rules it describes.

## 1. Vision

A single-player, turn-based strategy game on a hex map. The player is Rome, the
only playable faction, and begins as one city-state in central Italy. The goal
is to build the Roman empire. There is no win screen: the game is an open
sandbox marked by milestones.

Every turn asks one question in different forms: **prosperity or might?**
Legions consume the same people, food and money that grow cities.

The game is for personal use and is not published or sold.

### Inspirations

- **Civilization VI** for the campaign layer: hex map, districts, separate tech
  and culture trees, great people, a bright stylized semi-3D look.
- **Total War: Rome II** for the setting, the map extent and the feel of
  provinces, armies under generals and Roman politics.
- **Divide et Impera** (a Rome II mod) for economic depth: population classes,
  supply, seasons, army reforms and regional auxiliaries.

The game borrows mechanics and ideas. It contains no art, audio, map files or
data tables from any of them. History itself is the main source.

### Out of scope

Real-time tactical battles, playable factions other than Rome, multiplayer.

## 2. Decisions

| Topic | Decision |
| --- | --- |
| Target machine | MacBook Pro, M4, 24 GB |
| Engine | Godot 4.8, GDScript |
| Look | Semi-3D hex map, tilted camera, stylized low-poly models generated in code |
| Start | Rome as a lone city-state, 509 BC, strict history |
| Turn length | One season, so four turns a year *(tune)* |
| Map extent | Britain and Iberia to Bactria, North Sea to the Sahara and Arabia |
| Armies | Capped stacks under a general, cap 6 *(tune)* |
| Cities | Districts on their own tiles |
| Winning | None. Sandbox with milestones |

A campaign from 509 BC to the empire's height in AD 117 is about 2,500 turns at
four turns a year. That is long. The turn length is the first thing to revisit
once the core loop is playable; two turns a year halves it.

## 3. The map

- Pointy-top hexes on axial coordinates. One hex is 20 km across, which makes
  the full extent 351 by 278 hexes.
- Built from real geography: coastlines, mountains, rivers, climate.
- Terrain types: plains, hills, mountains, forest, marsh, desert, coast, sea,
  with rivers on hex edges. Terrain sets movement cost, defence, food and
  supply.
- Regions group hexes around a main settlement and carry a historical name.
  Regions are the unit for population, incorporation status and auxiliaries.
- Fog of war: unexplored, explored, visible.
- The full extent exists from the first playable build. Detail and content are
  filled in outward from central Italy.

### Map rules

| Terrain | Movement cost | Defence |
| --- | --- | --- |
| Plains, desert | 1 | 0% |
| Hills, forest | 2 | +25% |
| Marsh | 2 | -10% |
| Mountains | 3 | +50% |
| Coast, sea | Closed to land units | |

All values are *(tune)* and live in `data/terrain.json` and `data/rules.json`.

- Coast is shallow water: any sea hex that touches land.
- Crossing a river costs 1 extra movement point, and gives the defender +25%.
- A region has a name, an owner and one settlement hex. A hex belongs to at
  most one region. A region is the territory of the city on its settlement;
  see "City rules" for how it grows.
- Sight is 2 hexes from a stack and 2 from the settlement of a region the
  faction owns. A hex that drops out of sight stays explored: its terrain is
  known, the stacks on it are not.
- The map is stored as a rectangle in odd-r offset rows; the rules use axial
  coordinates.

### How the map is made

`tools/geography/build_map.py` writes `data/maps/mediterranean.json` from open
geographic data. Run it again after changing its settings or
`tools/geography/settlements.json`. The game only reads the finished file.

- The map is a rectangle on a Lambert conformal conic projection (central
  meridian 30.5 E, standard parallels 28 N and 48 N), so shapes and distances
  stay close to true from Britain to Bactria.
- Sea is land below sea level that connects to the map edge, plus the large
  lakes and the Caspian. Coastlines are today's, not those of 509 BC.
- Mountains and hills come from measured height and from how much the height
  varies inside a hex. The thresholds are *(tune)*.
- Desert comes from named desert areas, with a hand-set box for Arabia.
  Desert hexes along a river become plains, which gives Egypt its Nile valley.
- Rivers are real courses snapped to hex edges. A short list of historically
  important small rivers, such as the Tiber, is added by name.
- Forest is a guess: a fixed scatter, thicker in the north (half the open land
  above 45 N, a fifth above 37 N, little further south). Ancient forest cover
  is not in the data. Marsh is placed by hand at known sites such as the
  Pomptine marshes.
- Each settlement in `settlements.json` gets its hex and the land hexes next
  to it. The rest of its territory grows in play. The file lists about 200
  settlements from Britain to Bactria, each with the people who live there
  and the size of its city.
- A settlement marked optional is left out, with a note from the builder,
  when it would crowd one listed before it or has no land on the map. So
  the order of the list is the order of importance. At this spacing Greece
  keeps Athens, Sparta, Macedon, Epirus and Thessaly but not Corinth or
  Thebes, Sicily keeps two cities, and Ionia is held by Sardis alone.
- **Spacing.** Settlements are at least 7 hexes apart, which leaves 6 free
  hexes between two cities *(tune, `city_spacing`)*. At 20 km a hex the towns
  of Latium and southern Etruria would sit on top of each other, so the
  closest neighbors of history (Veii, the Latin towns, the Sabines, Capua)
  are left out, and each people is shown by one city: Clusium for the
  Etruscans near Rome, Bovianum for the Samnites. The builder stops if two
  settlements are closer than the spacing, and a new city cannot be founded
  closer than that to another.

## 4. Cities and districts

A city occupies a centre tile and works the tiles around it. Buildings go into
districts, each placed on its own tile within the city's reach.

| District | Purpose | Example buildings |
| --- | --- | --- |
| Forum | Trade, administration, politics | Market, basilica, curia |
| Temple precinct | Religion and divine favor | Altar, temple, sanctuary |
| Military camp | Recruitment, training, supply depots | Barracks, armory, granary |
| Academy | Science | Library, school of rhetoric |
| Theatre quarter | Culture | Theatre, odeon |
| Harbor | Sea trade, fleets, sea supply | Docks, shipyard, lighthouse |
| Workshops | Production | Smithy, quarry works |
| Aqueduct and baths | Growth and public order | Aqueduct, baths |

City yields: food, production, wealth, science, culture, favor, public order.

### City rules

All numbers are *(tune)* and live in `data/rules.json`, `data/terrain.json`,
`data/districts.json` and `data/buildings.json`.

- **Territory.** A city controls the hexes of its region. A new city holds
  its own hex and the six around it. Each citizen after the first adds 2
  hexes *(tune)*, taken one at a time: the hex must touch the territory, lie
  within 3 hexes of the centre, belong to no one and not be deep sea; the
  nearest goes first, then the richest. Territory is never given back. The
  map shows it with a border in the owner's color. A captured city keeps its
  territory under the new owner.
- **Worked tiles.** A city works tiles of its territory: one tile per
  citizen, the best first.
- **Tile yields.** Plains 2 food 1 production; hills and forest 1 food
  2 production; mountains 1 production; marsh 1 food; coast 1 food 1 wealth;
  sea 1 food. The centre tile gives at least 2 food and 1 production.
- **Other yields.** The city itself gives 2 food, 2 production, 1 science,
  1 culture and 6 public order. Each citizen gives 1 wealth and 1 science and
  costs 1 public order. Buildings add their own yields.
- **Growth.** Each citizen eats 2 food. The surplus is stored, and at
  10 + 5 per citizen + the square of the citizens stored the city gains a
  citizen, so large cities grow slowly. A city that cannot feed
  itself loses one.
- **Stockpiles.** Wealth, science, culture and favor from all of a faction's
  cities pile up each turn. Public order is a level, not an income; its
  effects come with step 3.
- **Build queue.** Production is spent on the first item in the queue: a
  unit, a district or a building. A finished unit joins the stack on the
  city, and waits if that stack is full. A city with an empty queue turns
  half of its production into wealth.
- **Districts.** One of each kind per city, on a land tile of its own
  territory. A district tile is no longer worked. A building needs its district
  built or ahead of it in the queue.
- **Sight.** A city sees 3 hexes.

First districts and buildings: forum (market, curia), military camp
(barracks, granary), temple precinct (altar, temple).

## 5. Economy

### Population

Each region holds four classes. Units cost headcount from a specific class, and
losses are replaced from the same class in the unit's home region.

| Class | Role | Ideal share *(tune)* |
| --- | --- | --- |
| Patricians | Officers, cavalry, administration | 5% |
| Plebeians | Legionaries, trade, crafts | 15% |
| Proletarii | Farm and city labour, light troops; legionaries after reform | 80% |
| Foreigners | Auxiliaries, labour | Depends on conquest |

- Growth depends on food, public order, taxes, buildings, war damage.
- Shares far from the ideal change income: too few patricians hurts
  administration, too few plebeians hurts trade and craft, and so on.
- Conquered people arrive as foreigners and romanize slowly, faster with
  higher incorporation status.

### Population rules

The first version of the classes, as built. All values are *(tune)* and live
in `data/rules.json`; a unit's class and headcount are in `data/units.json`.

- **Classes.** Each citizen of a city stands for 1,000 people: 5% patricians,
  15% plebeians and 80% proletarii, less the share who are foreigners. Each
  class has a pool of manpower that fills toward that capacity by 5% of it a
  turn.
- **Raising units.** A unit takes its headcount from its class when it is
  finished: hoplites 150 plebeians, leves 150 and funditores 100 proletarii,
  equites 50 patricians, a baggage train 50 proletarii. A unit cannot be
  queued, and waits in the queue, while its class lacks the men.
- **Replacing losses.** A unit's recovered health is men from the same class
  in its home city, the city that raised it, or its faction's oldest city if
  that one is lost. With the pool empty the unit does not recover.
- **Income.** A class with men missing does its work worse, in proportion:
  patricians up to half of science and culture, plebeians up to half of
  wealth and a quarter of production, proletarii up to a quarter of food.
- **Foreigners.** A conquered city is 100% foreign: no citizen classes to
  recruit from, and 1 public order lost for every 25% foreign. The share
  falls by 2 points a turn. Incorporation status will change that speed, and
  auxiliaries will be raised from foreigners, when those rules arrive.
- Not built yet: growth of classes from taxes, public order and war damage.

- **Rungs.** See "Incorporation rules" in section 11 for how a conquered
  city's rung changes its manpower and romanization.

### Supply and seasons

- Each army carries supplies for a number of turns *(tune: 4)*.
- Armies refill in friendly territory, faster near granaries and harbors.
- In hostile territory an army forages, which strips the region and angers its
  people, or draws on a supply line back to friendly land that can be cut.
- An army out of supplies loses men and morale each turn.
- Winter cuts foraging and movement; campaigning in winter is a real cost.
- Fleets extend supply lines along coasts.

### Supply and season rules

The first version of the rules above, as built. All values are *(tune)* and
live in `data/rules.json`.

- **Seasons.** One turn is one season. Food from the city centre and from
  worked tiles is 100% in spring, 110% in summer, 140% in autumn and 50% in
  winter. In winter every unit has 1 movement point fewer. The map is tinted
  by season.
- **Supplies.** Every unit carries supplies for 4 turns.
- **Fed from home.** A stack within 2 hexes of land its faction holds is
  supplied from there and its units refill.
- **Foraging.** Elsewhere a stack lives off its hex, which feeds 2 units for
  each point of food the terrain gives (plains 4, hills and forest 2,
  mountains and desert none), and half that in winter. A stack larger than
  that eats one turn of supplies.
- **Baggage train.** A support unit that takes one place in the stack and
  carries 8 turns of supplies for all of it. The train is eaten first. It
  is loaded again at home.
- **Starving.** A unit with no supplies loses 10 health a turn and does not
  recover until it is fed again. Computer armies with no supplies go home.
- Not built yet: supply lines that can be cut, foraging that strips a region
  and angers its people, granaries and harbors, and fleets.

### Money and trade

Wealth comes from taxes, trade routes, tribute and plunder. Spending goes on
army upkeep, buildings, games and festivals, and bribes. Tax level trades
income against growth and public order.

### Money rules

The first version, as built. Values are *(tune)* and live in `data/rules.json`.

- **Taxes.** A faction's tax level is low, normal or high. Low halves a
  city's wealth and adds 1 food and 1 public order; high adds half again to
  wealth and costs 1 food and 2 public order.
- **Trade routes.** A city trades with the nearest cities within 12 hexes
  whose owners are not at war with its owner: one route, one more with a
  forum, one more with a market. A route pays 1 wealth, 2 with a foreign
  city. War cuts the routes.
- **Upkeep.** Four units for each city serve at their own cost, as the
  citizen levy did. Each unit beyond that costs 1 wealth a turn. A faction
  that cannot pay is left with nothing, and its units lose 5 health a turn
  and do not recover.
- **Plunder.** Taking a city pays 10 wealth for each of its citizens.
- **Unrest.** A city with public order below 0 builds at half speed.
- Not built yet: upkeep for buildings, trade agreements, tribute demands.

## 6. Tech and culture

Two separate trees, each advanced by its own yield.

- **Tech tree (science).** Engineering, agriculture, metallurgy, seafaring,
  siegecraft, roads. Unlocks buildings, units and improvements.
- **Culture tree (culture).** Law, institutions, religion, philosophy,
  citizenship. Unlocks policies, governments, incorporation levels and great
  people.

Both trees include boosts: a concrete deed that halves a node's cost, such as
"fight a naval battle" for a seafaring tech.

### Tree rules

- Nodes are content in `data/tech_tree.json` and `data/culture_tree.json`.
  A node has a cost, the nodes it requires, what it gives and a boost.
- A faction picks one node to work on in each tree. Science and culture
  pile up in its stockpile, and at the end of a turn the node is completed
  if the stockpile covers its cost. What is left over is kept.
- A node gives either new things to build (units, buildings, districts) or
  a yield added to every city. Anything no node unlocks can be built from
  the start.
- A boost is earned by a deed, at any time before the node is complete, and
  halves its cost for good.
- Each faction learns for itself. Computer factions work on the cheapest
  node open to them.

- A node may also carry a `bonus` that other rules ask for through
  `Trees.bonus`: `moves_at_home` (movement for an army that starts its turn
  in its owner's land), `sea_moves`, `siege_attrition` (extra health a
  besieged garrison loses), `heal` and `upkeep_percent`.
- Deeds that count toward boosts: districts and buildings built, battles
  won, settlements taken, the largest city's population, alliances formed,
  trade agreements made and triumphs held.
- Every node gives something concrete, and no node costs less than a node
  it builds on. Both are tested.

The trees run from the early Republic to the high Empire: 30 technologies
(about 61,000 science in all) and 26 culture nodes (about 60,000 culture).
Costs rise steeply by era so that the late nodes need an empire's worth of
cities. They are first guesses *(tune)*.

**Technology**, by line:

- *War*: sling drill (slingers), archery drill (sagittarii), iron working
  (armory), siegecraft and torsion artillery and the engineering corps
  (harder sieges), field medicine (healing), arms workshops (fabrica),
  military logistics (upkeep -15%), heavy cavalry (equites cataphractarii),
  frontier works (public order).
- *Building*: masonry (production), road building (+1 movement at home),
  aqueducts (the aqueduct district), concrete (public baths), sewer building
  (sewers), water mills (production).
- *Farming*: grain storage (granary), two-field farming, olive and vine,
  great estates (food and wealth).
- *Trade and the sea*: weights and measures (market), coinage (mint),
  banking (basilica), state post, shipbuilding, harbor works and great
  harbors (+2 movement at sea each), glassblowing (wealth).

**Culture**, by line:

- *Religion*: sacred law (temple), triumphal rites, pontifical college
  (favor), imperial cult (temple of the imperial cult).
- *Shows*: public games, drama (the theatre quarter and the theatre),
  gladiatorial games (amphitheatre), chariot racing (circus).
- *Law and rule*: senate procedure (curia), census, civil law, latin
  rights, provincial administration, jurisprudence (wealth and order),
  praetorian guard (praetorian cohorts), Roman peace (upkeep -10%).
- *Letters*: Greek learning (library), rhetoric, historiography, golden age
  poetry, love of Greece (culture and science).
- *People*: patrons and clients, colonies, grain dole, citizenship for the
  provinces, child support (food and public order).

New with the full trees: districts **aqueduct** (public baths, sewers) and
**theatre quarter** (theatre, amphitheatre, circus); buildings basilica and
library in the forum, fabrica in the military camp, temple of the imperial
cult in the temple precinct; units sagittarii, praetorian cohort and equites
cataphractarii.

## 7. Armies and combat

- A stack is up to 6 units *(tune)* on one tile, led by a general. A stack
  without a general fights at a penalty of 25% of its strength *(tune)*.
- A tile holds one stack. Splitting a stack means moving some of its units
  to another tile, with or without the general. Moving onto a friendly stack
  merges into it, unless that would pass the cap or put two generals in one
  stack.
- A stack moves at the pace of its slowest unit: infantry 4 movement points a
  turn, cavalry 6 *(tune)*. Units that have not yet moved this turn can
  always take one step, whatever it costs.
- Units pass through friendly stacks. They cannot pass through or enter a
  tile held by another faction's stack; entering one becomes an attack once
  combat exists.
- Unit lines: heavy infantry, light infantry, cavalry, missile, siege, ships.
- Combat is resolved on the map. Inputs: unit strength and experience, stack
  composition, terrain, river crossings, supply state, season, general's
  abilities, fortifications. Outputs: losses by unit, retreat or rout,
  captured supplies, sieges advanced.
- Composition matters: for example cavalry adds pursuit losses on a win, and a
  stack with no missile troops suffers against one that has them.
- Sieges take turns, and consume the besieger's supplies as well as the
  defender's.

### Battle rules

All numbers are *(tune)* and live in `data/rules.json`.

- **Attacking.** A stack attacks an enemy stack on a neighboring tile, and
  only a faction it is at war with. It needs at least 1 movement point left
  and the attack uses up the rest. Everything on the attacking tile fights.
- **Power.** Each unit counts its strength scaled by its health. The total
  is changed by the modifiers below and by a die roll of plus or minus 15%
  for each side. The higher power wins; the defender wins a tie.

| Modifier | Effect |
| --- | --- |
| No general | -25% |
| Missile troops against a stack with none | +10% |
| Defender's terrain | As in the map rules |
| Attacked across a river | Defender +25% |
| Defending its own settlement | Defender +50% |
| Storming a defended settlement | Attacker loses 10 more health, win or lose |

- **Losses.** Each side's units lose health: 25% times the enemy's power
  over its own, between 5% and 90%, give or take 5 points a unit. A unit at
  no health is destroyed.
- **Pursuit and rout.** The loser takes 5% more for each cavalry unit of the
  winner. A side beaten by twice its power or more is routed and takes 20%
  more.
- **After the battle.** A beaten defender falls back one tile, away from
  the attacker and onto its own land if it can; with nowhere to go it is
  destroyed. The attacker then takes the tile. A beaten attacker stays
  where it stood.
- **Recovery.** Units regain 15 health a turn on their own faction's land
  and 5 elsewhere.
- **Sieges.** Enemy stacks next to a settlement besiege it when they have at
  least as many units as the garrison. Each turn of siege the garrison loses
  5 health, down to 50 and no further, and does not recover; the city builds
  at half speed. The besiegers lose 2 health a turn and do not recover
  either. All values are *(tune)*. Moving away, being outnumbered or making
  peace lifts the siege. A siege weakens a town but never takes it: the
  garrison has to be beaten in battle. The aim is that a full army of 6
  takes a neighboring town in a few turns, and that the 4 units Rome starts
  with cannot.
- **Taking a settlement.** A stack that ends the turn on an enemy settlement
  takes it: the region and any city there change hands, and the city's build
  queue is lost.
- **Reports.** Every battle leaves a report with both powers, the modifiers
  and each unit's health before and after. The game keeps the last 20.

### Sea crossing rules

Implemented in `src/sim/stacks.gd`, tested in `tests/test_sea.gd`. An army
needs no separate fleet: ships are assumed wherever it meets the shore.

- **Embarking.** An army on land moves onto a water hex next to it. This uses
  all the movement it has left. No army embarks in winter.
- **Sailing.** Afloat, every unit has `sea_moves` (8) each turn and every
  water hex costs 1. The route is found over water only
  (`Pathfinder.find_sea_path`). The winter penalty does not apply at sea.
- **Landing.** An army afloat moves onto a land hex next to it. This uses all
  the movement it has left. To reach a place inland the army first sails to
  the water beside the shore, lands, and marches on the next turn.
- **Afloat.** An army aboard ship cannot attack or be attacked, does not
  besiege, does not heal, and cannot forage, so it eats its carried supplies
  (a baggage train extends the voyage).
- **Not built yet.** Computer players never sail. There are no warships, sea
  battles, blockades or sea supply lines.


### Army reforms

Reforms change who can be recruited. They fire from pressure in the game, not
from a turn counter.

| Reform | Pressure that triggers it | Effect |
| --- | --- | --- |
| Manipular (Camillan) | Defeats against hill peoples and Gauls | Flexible maniples replace the phalanx |
| Polybian | Long overseas wars | Better equipment, standard legion structure |
| Marian | Plebeian manpower exhausted | Proletarii serve as legionaries; armies grow loyal to generals |
| Imperial | Government becomes an Empire | Standing professional army, fixed frontiers |

### Auxiliaries

Each region offers its own auxiliary unit types, recruited from foreigners:
Balearic slingers, Numidian cavalry, Cretan archers, and so on.

### Roster rules

- Every unit belongs to a **roster**, the people who fight that way:
  Italic, Roman, Greek, Punic, African, Celtic, Germanic, Iberian, Balkan,
  steppe, Persian, eastern, Egyptian or Arab. The baggage train belongs to
  none and anyone can build it.
- Every faction lists the rosters it raises as its own. Rome has the Italic
  and the Roman roster, Carthage the Punic and the African, Persia the
  Persian and the eastern.
- Every region names the people who live there. A unit marked as an
  **auxiliary** can also be raised by a foreign owner in a city of its own
  people: Numidian cavalry in Numidia, Cretan archers among Greeks, Celtic
  noble cavalry in Gaul. Auxiliaries are drawn from the city's foreigners,
  whatever class they come from at home.
- The city panel lists only the units a city can raise.

### Reform rules

Reforms are in `data/reforms.json` and happen only to Rome, in order.

- **Manipular.** After 3 lost battles. Hoplites and leves can no longer be
  raised; hastati, principes, triarii and velites can.
- **Polybian.** After 80 turns at war. Heavy infantry fights 10% better; a
  stack gets the average over its units.
- **Marian.** After 8 turns with the plebeians of Rome's oldest city at a
  quarter of their number or less. The maniples are replaced by legionaries
  raised from the proletarii.
- **Auxiliaries.** Auxiliary infantry, cavalry and slingers are raised from
  the foreigners of a city. Regional types come with step 4.
- Not built yet: the Imperial reform, which waits for the Empire.

## 8. Politics and government

### The Republic

- The Senate holds factions, broadly optimates and populares. Their support
  gates declarations of war, laws and appointments.
- Two consuls serve each year and command the main armies.
- Characters climb the cursus honorum: quaestor, aedile, praetor, consul,
  censor. Offices grant abilities and build ambition.
- In an emergency the Senate can appoint a dictator for a limited term.
- Triumphs reward victories with culture, favor and a general's popularity.
- Crises arrive from the state of the game: land reform when proletarii swell
  and plebeians shrink, the Social War when allies are denied citizenship.

### Senate rules

What is built so far. The cursus honorum, laws and the two parties' own
votes are not built yet; `populares` is tracked for the later crises.

- Rome has a Senate from the start. Its **support** runs from 0 to 100 and
  starts at 60.
- Support changes with events: a battle won +3, a battle lost -5, a city
  taken +8, a city lost -15. Once a year: -1 while at war, +2 at peace
  while below 60, -1 under high taxes, +1 under low taxes. High taxes also
  add 1 to the populares each year and low taxes remove 1.
- **War needs the Senate.** Rome can declare war only with support of 40 or
  more, unless a dictator is in office.
- **Eight leading senators** are tracked, each with an age, a skill of 1 to
  5 and an ambition of 1 to 5. Each year they age; past 60 each has a 1 in 5
  chance to die, and new men fill the gaps.
- **Two consuls** are chosen at the end of each winter: the most ambitious
  senators aged 42 or more, never the same men two years running. They take
  command of Rome's two largest armies, except armies led by someone who is
  no senator, such as a great general. An army led by a consul fights 2%
  better for each point of his skill.
- **A dictator** can be named when an enemy army stands within 3 hexes of a
  Roman city. For 2 turns (six months) every Roman army fights 15% better
  and war needs no vote. Twenty turns must pass before the next one.
- **A triumph** can be held for each city taken. It costs 20 wealth and
  gives 15 culture, 5 favor and 10 support.

### Events

Events put a moment of Roman history before the player as a choice. They
are content in `data/events.json`.

- Only the player gets events. At most one waits for an answer at a time.
- An event has conditions, a chance per turn once they hold, and two or
  three choices. **Dated events** come once, from a given year: the plebs
  walk out (494 BC), the laws on bronze (451 BC), marriage between the
  orders (445 BC), Gauls beyond the Apennines (390 BC), a plebeian for
  consul (367 BC). **Recurring events** come back after a cooldown: grain
  shortage, sickness, prodigies. **Crises** follow the state of the game:
  land for the plebs when 40% of the capital's plebeians are missing and the
  populares stand at 45 or more, the allies asking for citizenship when
  three cities are below full citizenship, war weariness when the Senate's
  support is under 35 in a war.
- A choice can change wealth, science, culture, favor, the Senate's support,
  the populares, the class pools of every city, raise units in the capital,
  and leave a **mood**: a public order change in every city for a number of
  turns. A choice that costs more than the treasury holds cannot be taken.
- If the player ends the turn without answering, the first choice he can
  afford is taken.
- When several events are due in one turn, the earliest dated one comes
  first.

### Transition to Empire

The player may move to an Empire once a general or statesman is powerful
enough. Opposition from the Senate and from rival generals is measured; if it
is high, the attempt triggers a civil war in which part of the army and some
provinces side against the player. An Empire has stronger central control and
a standing army, and carries succession risk and no Senate check on mistakes.

### Empire rules

- **Conditions.** Rome can become an Empire when it holds 8 cities, the
  Marian reform has passed (the legions follow their generals), and there
  is a strong man: a living great general, or a senator with skill and
  ambition of 4 or more.
- **Opposition** runs from 0 to 100: half the Senate's support, plus 10 for
  each other senator with ambition of 4 or more, less half the populares,
  less 15 while a dictator is in office.
- With opposition under 25 the change passes in peace. At 25 or more it is
  **civil war**: each city but the capital, and each army outside the
  capital, goes over to the Senate's party with a chance equal to the
  opposition. A city takes the army inside it along. The army of a great
  general never leaves him. The Senate's party is a faction of its own, at
  war with Rome.
- **An Empire** has no Senate: war needs no vote, and there are no consuls,
  dictators or triumphs. Every city gets +1 public order. The **Imperial
  reform** passes at once: heavy infantry fights a further 10% better.
- **Succession.** The emperor ages each winter. Each year he has a 2% chance
  to die, 17% from the age of 60. His heir owes the legions a donative of
  30 wealth; if the treasury cannot pay it, every city has -2 public order
  for 8 turns. One succession in four a usurper rises: each city but the
  capital and each army outside it follows him with a 20% chance.

All values are *(tune)* and live in `data/rules.json`.

## 9. Great people

Named historical figures appear when their era and the conditions fit. They
are units on the map or attached to cities and stacks, each with special
abilities.

| Kind | Examples | Typical abilities |
| --- | --- | --- |
| Generals | Camillus, Scipio Africanus, Marius, Caesar | Combat bonuses, forced marches, loyalty of troops |
| Statesmen | Cato the Elder, Cicero, the Gracchi | Sway the Senate, pass laws, diplomacy |
| Engineers | Appius Claudius, Vitruvius, Agrippa | Roads, aqueducts, faster districts |
| Writers | Ennius, Virgil, Horace, Livy | Culture bursts, romanization, legacy bonuses |

Great people age and die. Ambitious ones can become threats.

### Great people rules

The first 17 figures are in `data/great_people.json`.

- A figure may appear in any turn of the years he was active, with a 15%
  chance a turn *(tune)*, and dies when those years are over.
- Statesmen, engineers and writers add their yields to every city of the
  faction. Writers also bring culture at once when they appear.
- A great general is put at the head of one stack and adds his strength to
  it; some add more when the stack is attacked. When he dies the stack has
  no general.
- Not built yet: figures as units on the map, ambition and threats.

## 10. Religion

- The player chooses patron deities to emphasize, a small number at a time
  *(tune: 3)*.
- Favor with a deity rises from altars and temples in temple precincts, from
  festivals and sacrifices, and from deeds the god approves of.
- Favor unlocks tiers of buffs matched to the god.
- Neglected gods lose favor, and ill omens follow at low favor.

| Deity | Domain |
| --- | --- |
| Jupiter | Authority, public order, diplomacy |
| Mars | Armies, recruitment |
| Juno | Growth, loyalty |
| Minerva | Science, crafts, strategy |
| Ceres | Food and harvests |
| Mercury | Trade and wealth |
| Neptune | Fleets and sea trade |
| Vesta | Stability of Rome itself |
| Venus | Culture, and the Julian line |
| Apollo | Culture, health |

Foreign cults such as Cybele or Isis can be adopted through events.

### Religion rules

The gods and their gifts are in `data/deities.json`.

- A faction has up to 3 patron gods. The favor its cities yield each turn is
  shared equally among them, up to 100 each.
- Each god has two tiers of gifts, at 25 and 70 favor, given to every city
  of the faction. Mars adds 5% and 10% to strength in battle.
- A festival costs 30 wealth and adds 10 favor with every patron.
- A god who is no longer a patron loses 2 favor a turn. When that costs him
  his first tier, ill omens lower public order by 1 for 8 turns.
- Not built yet: deeds a god approves of, foreign cults, computer factions
  choosing patrons.

## 11. Diplomacy and incorporation

### Rival powers

Carthage, Egypt, the Greek city-states, Epirus, the eastern kingdoms and the
Gauls, plus independent city-states around the Mediterranean. Because history
is strict, powers appear when they did: in 509 BC the neighbors are Etruscans
(Clusium, Pisae, Felsina), Samnites, Picentes, Ligurians and the Greek
colonies of the south (Elea, Taras, Syracuse, Akragas).

The campaign of 509 BC founds a city with a garrison on every settlement of
the map: about 190 cities of about 135 peoples. Persia is one empire of
more than forty cities from the Nile to Bactria, Egypt included, as it was.
Carthage holds North Africa, Sardinia and Ibiza. Most other peoples hold
one city: Greek cities, Celtic, Germanic, Iberian and Balkan tribes, steppe
peoples, Numidians, Arabs.
Epirus as a power, Ptolemaic Egypt and the successor kingdoms emerge around
300 BC through scripted events.

Diplomatic actions: trade agreements, tribute, alliances, guarantees,
non-aggression, demands, war and peace terms.

### Later powers

`data/emergences.json` is a schedule of moments at which the map changes
without the player's doing. Each has a year and can hand regions to a
faction, give it units, new rosters and a new appetite for war.

| Year | What happens |
| --- | --- |
| 400 BC | Gauls take Felsina: the Boii of the Po, very warlike |
| 359 BC | Macedon gains the Hellenistic roster (phalangites, Companions), Thessaly and an army |
| 331 BC | Alexander: every Persian region goes to Macedon |
| 323 BC | Ptolemy takes Egypt and Judea from Macedon |
| 321 BC | Armenia and Atropatene become kingdoms |
| 312 BC | Seleucus takes Asia from Syria to Bactria; the Nabataeans replace Edom |
| 301 BC | Cappadocia becomes a kingdom |
| 297 BC | Pyrrhus: Epirus gains a phalanx, elephants and a great appetite for war |
| 281 BC | Pontus and Pergamon |
| 278 BC | Galatians settle in Phrygia |
| 250 BC | Greco-Bactria |
| 247 BC | Parthia, with horse archers and cataphracts |
| 237 BC | The Barcids take southern Spain for Carthage |

- Nothing is ever taken from the player. A region the player holds is
  skipped.
- A successor takes a region only from its historical forerunner. If the
  player or another power has changed history, for example by conquering
  Egypt first, the moment passes with less effect or none.
- A region changes hands with its city and the armies standing in it.
- The player reads of each moment in the log.
- Each faction has an **aggression** percent that scales its chance to look
  for a war: tribes 100 to 120, steppe peoples 150, Greek cities 70,
  Persia 10. A moment can change it.
- The schedule runs only in the campaign of the whole map.

### First diplomacy rules

- Two factions are at peace, at war or allied. Everyone starts at peace.
- Declaring war on a faction brings its allies into the war against the
  attacker. An alliance has to be ended before war can be declared.
- A computer faction accepts peace once the war has lasted 4 turns, unless
  it is more than 20% stronger than the one asking. It accepts an alliance
  when the two share an enemy, or when the one asking is the stronger.
  All *(tune)*.

### Treaty rules

Implemented in `src/sim/treaties.gd` and `src/sim/diplomacy.gd`, tested in
`tests/test_treaties.gd`. All numbers *(tune)*. Only the player makes these
offers so far; computer players keep truces and weigh guarantees.

- **Reach.** Trade, guarantees and demands need a city of each side within
  `diplomacy_reach` (40) hexes of each other.
- **Trade agreement.** Between two peoples not at war. Each earns
  `trade_agreement_income` (3) wealth a turn for each city of the smaller
  partner, up to `trade_agreement_max_cities` (4). Either side may end it by
  notice.
- **Guarantee.** The guarantor goes to war with whoever attacks the protected
  people. A computer player adds the guarantors' strength to its prey's
  before it attacks. Keeping the promise gives +5 reputation. It may be
  withdrawn by notice.
- **Demand.** A people at peace pays `demand_per_city` (40) wealth for each
  of its cities, as far as its treasury goes, if the one demanding has at
  least twice its strength. Each demand costs 3 reputation, paid or not, and
  the same people cannot be pressed again for 20 turns.
- **Truce.** Peace is followed by a truce of `truce_turns` (20).
- **Peace terms.** Every city captured in a war is counted. The advantage of
  one side is 2 for each city taken (less those lost), +1 for one and a half
  times the other's strength or +3 for three times (the same against it when
  weaker), and +1 once the war has lasted `long_war_turns` (12). Peace with
  nothing owed follows the first diplomacy rules. With an advantage of 2 the
  loser pays an indemnity (`indemnity_per_city`, 60, for each of its cities);
  with 3 it pays tribute (`tribute_per_city` for each city, for 20 turns);
  with 4 it cedes the city nearest to the winner, never its last.
- **Reputation.** From -100 to 50, starting at 0. Declaring war during a
  truce costs 25, on a trade partner 15, on a people one has guaranteed 20.
  Below -20 nobody agrees to trade or to an alliance. It moves one step back
  toward 0 at the end of each winter.


### Computer players

Every faction but Rome is run by the computer, through the same commands
the player uses. Each turn a computer faction:

- **Decides on war.** When it is at peace with everyone, it has a 1% chance
  a turn *(tune)* to look for a war, scaled by its people's aggression
  (Persia 10%, Carthage 50%, others 100% of that chance). It then declares
  war on the weakest neighbor it is at least as strong as. A neighbor is a
  faction with a settlement within 14 hexes of one of its own that can be
  reached over land: there are no fleets yet, so nobody goes to war across
  the sea. It never attacks the player in the first 12 turns. It makes peace
  with another computer faction after 8 turns of war if it is the weaker.
- **Builds.** It keeps 3 units at peace and 6 at war, plus 1 and 2 more for
  each city after its first, raised from its own rosters, and otherwise
  adds districts and buildings.
- **Moves.** A stack attacks an enemy near one of its settlements if the
  odds favor it. Its largest stack also goes after enemies farther away and
  marches on the nearest enemy settlement: it storms a garrison it can beat
  and camps next to one it cannot, to besiege it. No stack marches abroad
  while an enemy it cannot beat stands near home. Other stacks go home.
  Armies ignore targets more than 30 hexes away or across the sea, and give
  up on a route after looking at 2,500 hexes, which keeps a turn of the
  whole world at about a sixth of a second.

Whole games run without a window: the computer can play Rome as well, and
the same seed always gives the same game. The scenario
`data/scenarios/509bc_italy.json` sets up Italy and Sicily alone, for tests
and quick games.

### The incorporation ladder

City-states and peoples can be brought into the Roman system by degrees. Each
rung trades their autonomy for taxes, manpower and loyalty.

| Rung | Autonomy | Rome gains |
| --- | --- | --- |
| Ally (socius) | Self-governing | Troops in wartime, no taxes |
| Latin rights | Self-governing, trade and marriage rights | More troops, faster romanization |
| Citizenship without the vote | Roman law, no say in Rome | Taxes and legionary manpower |
| Full citizenship | Part of Rome | Full taxes and manpower, political weight |
| Client kingdom (outside Italy) | Own ruler | Tribute, buffer, auxiliaries |
| Province (outside Italy) | Roman governor | Taxes, auxiliaries; needs garrison |

Rungs are reached by treaty, by pressure or by conquest. Holding peoples at a
low rung for too long while leaning on their troops raises unrest.

### Incorporation rules

The rungs are in `data/incorporation.json`. A city its owner founded has no
rung. All numbers are *(tune)*.

| Rung | Taxes | Citizen manpower | Romanizes | Public order | Next rung costs |
| --- | --- | --- | --- | --- | --- |
| Ally | None | Half | 2 a turn | 0 | 20 culture, at most 75% foreign |
| Latin rights | None | Three quarters | 3 a turn | 0 | 40 culture, at most 50% foreign |
| Citizenship without the vote | Full | Three quarters | 3 a turn | -1 | 80 culture, at most 25% foreign |
| Full citizenship | Full | Full | 4 a turn | +1 | |
| Province | Full | None | 2 a turn | -1, and -2 more with no garrison | 120 culture, at most 10% foreign |

- A conquered city in Italy starts as an ally; outside Italy, which for now
  means Sicily, as a province. A province can be raised straight to full
  citizenship.
- An ally or a city with Latin rights held on that rung for more than 40
  turns loses 1 public order, and 1 more every 20 turns, up to 4.
- **Client kingdoms.** A faction at war whose home is outside Italy, with
  half its enemy's strength or less, agrees to become a client: the war ends
  in an alliance and it pays 2 wealth a turn for each of its cities.

## 12. Milestones in place of victory

Examples: master of Latium, master of Italy, first province, destruction or
subjugation of Carthage, Mare Nostrum, the empire at its historical height.
Each records the date reached, for comparison with history.

### Milestone rules

`data/milestones.json` lists the milestones with the year Rome reached each
in history. The game checks them for the player at the end of every turn,
records the date of each once, and says in the log how it compares: "Master
of Italy, 301 BC: 29 years ahead of history."

| Milestone | Reached when | History |
| --- | --- | --- |
| First conquest | 2 cities | 396 BC |
| A power in Italy | 5 cities | 338 BC |
| Master of Italy | every region of Italy | 272 BC |
| First province | a city outside Italy | 241 BC |
| Carthage humbled | Carthage | 146 BC |
| Master of Greece | Athens, Sparta, Macedon | 146 BC |
| Heir of Alexander | Syria and Cilicia | 63 BC |
| Conquest of Gaul | Arverni, Aedui, Carnutes, Remi | 50 BC |
| The granary of the Nile | Memphis, the Delta, Thebes | 30 BC |
| Mare Nostrum | fourteen great ports from Gades to Tyre | 30 BC |
| The Principate | Rome is an Empire | 27 BC |
| Beyond the Ocean | a city in Britain | AD 43 |
| Dacia | the Dacian kingdom | AD 106 |
| The empire at its height | 100 cities | AD 117 |

A region held by a client kingdom of Rome counts as held. The Chronicle
screen shows the list with both dates.

## 13. Technical design

- **Rules are separate from graphics.** `src/sim/` holds pure game rules with
  no nodes, rendering or input. `src/ui/` reads state and sends commands.
- **State is one object** that serializes to a dictionary, which gives saving
  and loading and makes turns reproducible.
- **Saves are JSON files** of that dictionary with a `save_version`. An older
  save is brought up to date one version at a time before it loads; a save
  from a newer game is refused.
- **Content is data.** Units, buildings, trees, great people, deities and
  events live in `data/` files, not in code.
- **Randomness is seeded** so a turn can be replayed exactly in a test.
- **The map view is built in code.** Terrain, towns, districts and armies
  are low-poly meshes generated from the game state, drawn under a tilted
  camera that pans, zooms and rotates. Unexplored land is blank; explored
  land out of sight is dimmed. Terrain is drawn in blocks of 16 by 16 hexes
  and only explored blocks exist, so the cost follows what the player has
  seen and not the size of the map.
- **Everything in `src/sim/` is tested** headless, and the AI can play whole
  games without a window for balance checks.
- **Research reminder.** The tree window opens by itself when a tree has
  nothing in hand and something to pick: on the first turn and whenever a
  node has just been completed. It asks once a turn for each tree, waits
  for battle reports and events to be read, and closes when a node is
  picked.
- **The advisor.** `src/sim/tutorial.gd` with the steps in
  `data/tutorial.json`: ten first steps (choose research, use the build
  queue, end the turn, build a district, choose a patron god, raise an army
  of six, make an agreement with a neighbor, go to war, take a city, read
  the Chronicle). Each step has a condition on the state; the advisor shows
  the first step whose condition does not hold yet, and steps already taken
  are remembered at the end of each turn so they do not come back. The
  player can hide the advisor and bring it back from the Encyclopedia.
- **The Encyclopedia** (`src/ui/encyclopedia_panel.gd`) lists every unit,
  building, district, god, great person and kind of terrain straight from
  the data files, with what unlocks each.
- **Balance games.** `tools/balance/run_games.gd` plays whole games with
  every power run by the computer and prints a report: turn time, wars,
  powers left, city sizes, treasuries, nodes known and which powers
  collapsed. See `tools/balance/README.md`.

## 14. Build order

1. Design and repo setup.
2. Playable core in central Italy: map, Rome, districts, first tree branches,
   stacks, combat, neighbors, save and load.
3. Depth: population, supply, seasons, incorporation, Senate, great people,
   religion, reforms, first events.
4. The whole Mediterranean: every region populated, rival empires, full
   diplomacy and trees, transition to Empire, milestones, balance, tutorial.
