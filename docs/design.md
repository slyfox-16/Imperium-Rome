# Imperium: Rome

A single-player, pausable real-time colony builder for personal play on Apple
Silicon. Manor Lords informs the focus on families, land and physical work.
The colony has its own map, rules, interface, assets and progression.

You govern a small Roman colony on the Tyrrhenian coast. **Every family needs
a roof, a livelihood and a reliable way to get water up the hill.** Rome expects
grain and soldiers. The best vineyards lie beyond the walls, on ground already
used by your neighbors. What you build determines which promises you can keep.

![A courtyard cistern, the forum, an ox cart and the road through the harbor gate](harbor-gate.png)

*Concept art for the established colony. Follow the cart through the gate and
you should be able to explain where it came from, who it serves and what
happens if it arrives late.*

[Try the four-day shipping decision](harbor-gate.html) ·
[Gameplay research and archaeology](field-notes.md) ·
[First playable year](#the-first-playable-year) ·
[Godot build order](#godot-build-order)

## What you can play now

[Launch and controls](../README.md) · [Choose a camp](coast.png) · [Regional survey](region.png)

Choose a camp anywhere in the founding area on a 600 × 340 m coastal map.
The yard and two tracks arrive with the founders. All homes, farms, industry
and civic buildings are player decisions. New towns use the yard as the
pantry. Older saves continue to collect food at their existing forum.

[Starting supplies, deadlines, famine rules and charter costs](../README.md#founding-a-settlement)
cover the playable rules. Fishing outposts work along the coastal strip.
Survey parties take one household away from work for a return trip and
identify deposits within 92 m. A mine or quarry needs a road and a matching
surveyed vein within 12 m. Carts take stone, gold and finished bronze tools
to the yard. A timber crew supplies renewable construction wood.

Timely deliveries unlock one civic charter per year. The harbor and guild
can be built in either order. They unlock the civic forum and a larger town.
The game continues after this milestone. The [Civitas guide](civitas.md)
maps the 294 research entries to the 0.6 build, including its limits.

Each family has a permanent number, a principal worker, a partner and
sometimes an apprentice. An adult can tend a garden or help a field within
160 road meters. Workshop shifts accrue in ticks. The owner of an unfilled
shift can be called up if a spear and shield reach the yard. A levy loss leaves
dependents at camp for six days. A bed and six bread let them resettle.
Paid guards draw on the treasury separately.

A curved street uses a quadratic centerline sampled twice per lot. The same
segments carry freight and define entrances. The bend determines which side
receives homes. The player can vary plot depth from 15 to 27 meters. A plot of
at least 345 m² increases backyard yield. A surveyed field uses 3–10 corners
and scales harvest potential by area relative to 400 m². The preview rejects
crossings, concavity and plots without access. Until a cart commits material,
the street and its entire row can be undone together.

At dawn the colony allocates labor, water and draft animals. Porters start
market, workshop, export and harbor trips. During the day wagons and porters
move along the road graph. Crews build, work and harvest. At dusk field crews
thresh, workshops use delivered inputs, merchants trade and stores collect
produce. Services reach homes before supper. Families consume perishable food
first. Disease, incidents, raids, accounts and mandate progress follow.
Council pauses the clock. Its food forecast uses current routes, stock and
diet rules. The address report shows the last service round.

After each successful grain levy the player can [choose an annual obligation](civitas.md#after-the-levy)
in addition to spending the charter on a public work. A harbor crew is
unavailable for other shifts for the duration of the sailing. Shipment
priority and cistern reserves affect who eats while the gate is closed.
The road obligation depends on a signed pact and a connected rally point.
The civic obligation measures sustained water service at occupied addresses.
A peaceful Pacification start needs two pacts and Dominion needs six
consecutive days of supplied operation in three outposts.

The government can sponsor families, tax covered houses and fund supply lines
to four districts. Water and combat use a network and a scheduled strength
calculation respectively. Maritime routes share ships with expeditions and
escorts. The remaining sections include broader design goals beyond this build.

## Founding the colony

The setting is a fictional Latin colony inspired by Cosa, founded in 273 BCE
after Rome took territory from Etruscan Vulci. The player directs successive
local magistrates. The town, households, neighboring communities and outstanding
obligations persist across their terms. The game compresses the development of
the town and port. Its founding party and council decisions are fictional.
[Archaeological park of Cosa](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/)

### The first ten minutes

1. **Walk the ground.** The clock starts paused. Twelve households wait by a
   supply yard. Follow the existing path from an inland road past a standing
   crop and up to a ridge. A lower track winds to the landing. See the
   estimated time for a loaded cart to climb each route.
2. **Set the forum stakes.** Drag an axis across the saddle. Parallel survey
   lines preview streets and frontages. A broad square can hold a market and
   a meeting. It also consumes scarce level land. Leave the pegs in preview
   while comparing sites.
3. **Get a meal moving.** Draw a farm track and place a grain store, a
   milling yard and a shared oven. A builder and a driver leave the supply
   yard. Follow the first cart and compare its arrival to the estimate.
4. **Give someone a home.** Split one stretch of road into house lots. A
   corner lot can face the market, while a deep lot can feed its occupants.
   The first completed house goes to a named family from camp.
5. **Make the first promise.** Rome asks for grain. Preview the meals the
   shipment will cost and the last safe departure. Commit part now, hold
   some back or send an envoy once a council is established. Recall a late
   load while it is still on the road to feed the town.

### One landscape, several ways to play

The playable ground extends from ridge to shore. The long view shows travel
times, catchments and agreements with nearby communities. The player manages
one civic treasury and one population across the town and its dependencies.

| Starting charter | Pressure | Completion condition |
| --- | --- | --- |
| First Furrow | Inland farms, a single cart road and a small founding grant | House the founders, deliver the levy of grain and finish winter with seed for next year. |
| Harbor Gate | A dry hillside, a reliable spring below and a shallow landing | Keep every occupied block supplied through a dry season and fulfill three consecutive sailings. |
| The Broken Road | Disputed pasture and an unsafe crossing | Restore passage and keep it open for a season through agreement, escort or defense. |
| Open Colony | Player chooses terrain and pressures | Continue through annual reviews with personal objectives. |

Choose a name, a civic seal stamped on outgoing jars, terrain seed, starting
stores, rainfall variability, outside demands and armed threats. Show a survey
preview of soil, slope, existing users and landing access. A peaceful setting
keeps commercial and water disputes playable through negotiation. Completed
charters can continue. The colony ends when its last household leaves with
no arrivals due. Keep an annual save for trying a different decision.

## Land and people

### Surveying and construction

- Draw tracks with curves and optional alignment to a survey axis. A road
  crossing at the same height creates a junction. A bridge needs two banks
  and clearance. Cart paths depend on length, surface, load and direction of
  slope. A winding route can beat a steep shortcut uphill.
- Drag frontage along a street and pull back to choose depth. Adjust lot count
  or move a dividing line. Show area, door, cart entrance, roof catchment,
  access rights and estimated journey to the market. Farm boundaries follow
  drainage and terrain. Flag steep, overlapping or inaccessible sites before
  confirmation. Reserve a public path through a block when dividing it.
- Mark a quarry face, a cut area or a clay pit. Set a limit for felling and a
  protected strip along the stream. Clearing trees gives quick timber, then
  longer fuel journeys and fewer usable hunting grounds. Coppice and replant.
- Survey, clear, deliver, build, inspect. Show stakes, foundations, framing
  and roof as work advances. General crews take the highest-priority ready
  job, then the oldest. An unsupplied job releases its workers. Moving a plan
  is free until work begins. Demolition creates salvage at the site and
  previews displaced residents and interrupted routes.
- Wear follows use. Repair ruts with gravel, reline a leaking tank or replace
  an oven lining. A worn road slows carts. A failed span closes a route.
  Display the cost of a planned closure before committing workers.

### A household has an address

A named household holds one main work assignment and a small domestic time
budget. Household members have names, tasks and locations. Assign the
household to a workplace, cart crew, public works pool or watch. A reassignment
takes effect at a safe handoff. A cart driver finishes the load, a craft worker
finishes the batch. Preview hours lost to travel and the job being vacated.

| Use of a plot | What the player gains | What it costs |
| --- | --- | --- |
| Courtyard house | A pantry, a tiled catchment and a domestic cistern | Building material and cistern upkeep |
| Rear garden or poultry yard | Fresh food close to the door | Water or feed and domestic labor |
| Street shop (*taberna*) | Direct sales and shorter shopping trips | Frontage, inventory and a staffed counter |
| Potter's or weaver's house | A resident specialist with tools and storage | A household committed for the current order |
| Additional dwelling | Another family within an established block | Less growing space and more demand on shared water |
| Joined courtyard residence | Space to host a patron's undertaking and finance works | Two adjoining plots and a relocation agreement for any displaced household |

A block develops as individual decisions leave visible traces. Houses can
change use when space, supplies and occupants permit. A staffed shop can close
for the harvest. A dry household can draw public water if the route and queue
allow it. Archaeological references include domestic rain collection, merged
houses and street commerce. [Museum of Cosa](https://www.museidimaremma.it/museo/area-archeologica-e-museo-archeologico-nazionale-di-cosa/) · [House excavations](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/domus/)

### Settlement and belonging

At market day, prospective residents consider an available home, paid work or
a grant of land, recent access to meals and water, and safety. Inspect a
petition to see the binding condition. The player can offer a lease, invite a
specialist or wait. Temporary shelter gives displaced people time to recover.

Founding households, established local growers and arriving craftspeople have
different claims on land and different starting skills. Work experience and
apprenticeships build skill. Record debts, injuries, service and contributions
in each household's history. Shortages cause missed work and petitions.
Persistent hardship can lead to departure. A vacant workshop keeps its
equipment so an apprentice can take it over.

## Feeding the town

### A year on the coast

| Season | Decisions in the town | Decisions outside the gates |
| --- | --- | --- |
| Spring | Clear drains, mend streets, reserve storage and decide how many settlers to admit. | Sow pulses, shear sheep, repair boats and clear irrigation channels. |
| Summer | Allocate cistern draws, suppress fires and stage carts for grain. | Cut and thresh grain, carry it under cover, move flocks away from parched ground. |
| Autumn | Decide which contracts to honor before the weather turns. | Gather grapes and olives, press the crop, sow grain with the rains, spread manure. |
| Winter | Draw on stores, settle accounts, teach apprentices and repair roofs. | Rebuild bridges, coppice woodland and judge which crossings are passable. |

The calendar represents a Mediterranean growing season in game time.
The labor forecast overlays fieldwork, public works and levy days. Start a
late harvest at reduced yield. Crop history, moisture, soil and working time
determine the result. Rotate cereal, pulses and fallow. Grazing after harvest
returns fertility. Delayed sowing shifts risk into the next year.
[Republican agriculture](https://onlinelibrary.wiley.com/doi/10.1002/9781444338386.wbeah20007)

Oxen can haul or pull the plow. Mules move small loads on steep tracks.
Sheep give wool and milk. Pen size, fodder and water limit herd growth. Herds
can be bred, purchased, moved, sold or culled. Mark a protected breeding stock.
Fishing crews choose short lagoon trips or larger coastal catches exposed to
storms. A closed season restores depleted grounds. Gather nuts and hunt in
woodland while keeping enough habitat for the following year.

### Where products go

| Work and inputs | Useful output | Competing use or failure |
| --- | --- | --- |
| Field, threshing floor, granary, milling yard, oven | Grain → flour → bread | Reserve seed and grain owed to Rome before milling. |
| Garden, pulse field, dairy and fish landing | Fresh food, beans, cheese, fish | Eat fresh fish today or tie up salt and labor preserving it. |
| Salt pans, salting vats and pottery yard | Salted catch and sealed fish products | A backlog at the landing spoils before jars arrive. |
| Vineyard or olive grove, press and cellar | Wine or oil in transport jars | Vines and trees take years of land and care before returns. Oil also fuels lamps. |
| Managed woodland, saw yard and charcoal pit | Beams, boards, firewood, charcoal | Building, cooking and metalworking draw from the same woodland. |
| Clay pit, water, fuel and kiln | Roof tiles, pipes, domestic pots or amphorae | One firing occupies the kiln. A rushed order can delay rain collection. |
| Quarry, lime kiln and masons | Wall stone, mortar and cistern lining | Public water works compete with gate repairs. |
| Wool, flax, hides and craft yards | Cloth, tunics, sandals, harness and sails | A ship can consume the cloth set aside for winter clothing. |
| Ore or imported bars, charcoal, smith and woodworker | Tools, fittings, spears, shields and cart parts | An arms order may strand a broken wagon. |

Every workshop has a recipe, batch size, work time, local input and output
capacity, a production ceiling and a reserve for competing uses. A short
animation follows actual work. Changing the camera or speed preserves the same
quantities. Food expires by lot. Dry storage, salting and timely delivery
change what survives. Use the oldest suitable lot first.

### Every load has an owner

A household's pantry, a trader's warehouse and the public granary are distinct
stores. A player can authorize purchase, a contribution or emergency seizure.
The owner sees payment or a claim for restitution. Count only accessible,
uncommitted stock in the public reserve.

1. A site requests an input or offers an outgoing load. Match by priority,
   then waiting time and stable ID. Rank legal offers by travel time from
   driver to source to destination. Preview queue and loading time.
2. Reserve the exact lot and receiving space together. The cart carries the
   goods from pickup until unloading. At most one job can spend a unit. A
   canceled pickup releases both reservations.
3. At a delivery, look for a return load compatible with the vehicle and the
   next deadline. A quay worker can stage sealed water vessels while wine
   is unloaded. Pay the worker and count the handling time.
4. A closed gate forces a route check. A loaded cart reroutes, waits or takes
   its goods to authorized storage. Record any loss or spoilage. Goods in
   transit stay visible on the ledger throughout.
5. Households collect from a stocked counter or receive a scheduled delivery.
   A market has limited sellers, stalls and handling time. A family can afford
   bread and still miss supper if the counter runs dry before it arrives.

### Water, health and fire

Rainfall in millimeters times connected roof area in square meters gives
liters before collection loss. Apply roof efficiency, fill the household tank,
then divert overflow along a surveyed drain to a lower public tank or outfall.
Show the actual downhill route. A lined tank stores more between storms. A
leaking tank loses a measured amount each day. A spring at the foot of the
hill supplies the quay. Getting it uphill requires an animal, a crew and time.

Reserve draws for drinking, firefighting, workshops and gardens. A public
draw point has limited throughput. Covering a tank and moving waste downhill
reduce contamination risk. Ill households rest, a care crew brings water and
food, and a sanitation crew isolates the source. A fire spreads through dry
adjacent roofs until a bucket line, gap or rain checks it. Water spent saving
a building appears in tonight's forecast.

## The forum and the road to Rome

The first forum is reserved ground. A market day brings households, peddlers,
claims and news to one place. A meeting enclosure lets the player put one
public undertaking to a vote each season. A council house (*curia*) can record
longer agreements. Porticoes shelter stalls. A sanctuary on the high ground
hosts vows and festivals. Later prosperity can fund a basilica for disputes
or baths that consume fuel and water. These buildings reflect different
periods in the development of Cosa. [Forum and baths](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/foro-e-terme/)

### Public decisions

- **Land grants.** Survey a new field, inspect an existing grazing claim and
  offer rent, a shared path or another parcel. Closing the path without
  agreement can lose the next season's grazing compact and cost the town an
  ally. Show which holdings are affected before the vote.
- **Accounts.** Households earn from orders and sales. The treasury pays for
  public labor, relief, defense and imports. Collect a market fee, lease public
  land or accept a patron's offer. A patron may finance a covered market in
  exchange for first access to a berth. Show the duration and future cost.
- **Consent.** Show support by affected group and the reason for each
  position. An undertaking passes with a majority of the seated council.
  Record promised compensation as a dated obligation. A rejected proposal
  can return with changed terms next season.
- **Religion and public life.** A procession closes the sanctuary road for
  part of a day. Reserve offerings and a feast, divert carts or postpone.
  Keeping a public vow improves confidence among those who contributed.
  A shrine can double as a meeting place and an emergency water point.
- **Rome.** A courier brings a quantity, deadline and terms for grain, pack
  animals or service. Supplying the request builds standing that can secure
  engineers, an escort or a revised due date. A partial delivery leaves a
  named debt. Missing a deadline can cost a grant or bring a larger demand.
  Keep local confidence and standing with Rome visible separately.

### Landing, trade and neighbors

Start with a beach landing and an inland merchant. Build a shed, scales, a
water crew, then a quay and additional berths. Ships publish visits and cargo
space. Reserve slots for imports or exports, set a minimum stock and show net
payment after fees and freight. Cargo changes hands on acceptance. Repeated
sales into a small market lower its next offer. An arriving iron shipment
can wait offshore if both berths are occupied.

Nearby settlements have named needs, supplies and seasonal intentions. A hill
community may offer timber for grazing rights. A coastal rival can outbid the
colony for salt or offer a shared patrol. Their ledgers update each market
cycle from finite stocks, travel and commitments. An unfulfilled contract
affects the next offer. Contributions, mediation, restitution and mutual
defense change the terms. Highlight the next likely action and its cause.

Charter an upland quarry camp, a riverside farm or a fishing hamlet by securing
access and provisioning the first crew. Each draws households from the same
colony and can return cargo on the supply run. Put a steward in charge of a
route, reserve and hiring limit. The player still sees unmet deliveries and
can follow any cart across the landscape.

## Defense on the same streets

A raiding party wants grain, livestock or a captive convoy. Lookouts give
warning based on sight lines and watch coverage. A dispute can also end with
an exchange, a payment or a pledge. When armed threats are enabled, rivals
choose a target they can reach and a retreat route they expect to keep open.

**Before contact.** Draw a ditch or wall along the ridge. Assign a tower, a
gatehouse and a rally point. A wall has a construction face and needs stone
delivered to it. Closing the sea gate protects the granary but strands carts
and people below. Check the count outside. A timed opening with an escort
can bring them in. [Cosa's walls and gates](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/mura/)

| Force | How it arrives | Economic consequence |
| --- | --- | --- |
| Household levy | Muster equipped workers from a chosen neighborhood at the forum. | The preview lists missing labor, stopped batches and idle carts. |
| Civic watch | Pay a small permanent guard to patrol, sound alarms and hold gates. | Wages and rations compete with public works even during peace. |
| Allied contingent | Call in a treaty, allow travel time and provide a supply point. | A neighbor can later ask for the same service. |
| Hired escort | Contract a group for a route and a date. | Pay for the reserved period even if the convoy leaves late. |

**During a fight.** Drag a line to set facing and frontage for shielded
spearmen. Send javelin troops through a side lane. Order a group to hold,
screen, escort, fall back or disengage. Slopes, heat, load and running affect
fatigue. Cover, exposed flanks, nearby support and an open path home affect
cohesion. A broken group retreats. The player can pause and issue orders or
delegate to the watch captain with an explicit priority such as saving carts.
A longer blockade tests food and water inside the walls.

**Afterward.** Account for cargo recovered, injured and dead workers, damaged
homes and gear, and fields left uncut. Return survivors to previous jobs,
offer bereaved households relief and post vacancies. A successful defense
can still leave an urgent labor shortage. Reopening a safe route or getting
a convoy home can finish an encounter.

## How a colony grows

Every expansion enables a new decision and creates a recurring obligation.
The town can pursue several specialties if it can staff and maintain them.

| Milestone | What earns it | What opens | Continuing cost |
| --- | --- | --- | --- |
| Founding allotments | A roof per founding household and a complete food circuit | New petitions and apprenticeships | Feed and house arrivals |
| Public square | A working market, a public tank and an assembly site | Seasonal votes, festivals and paid civic crews | Market access, water and wages |
| Land settlement | A settled boundary dispute and a serviced rural route | Steward-managed holdings and reciprocal agreements | Keep paths open and pay agreed rents |
| Port of call | Weighing shed, loading crew and a completed sea contract | Scheduled sailings, combined loads and specialist imports | Freight, repairs and berth commitments |
| Regional trust | Fulfilled public undertakings and a protected supply route | Patronage, large works and requests for allied assistance | Keep grants and obligations in good standing |

A grain supplier lives by reliable reserves. A maritime town needs kilns,
containers and fast turnarounds. A fortified refuge spends scarce water and
storage on sheltering people from outside. Switching direction means changing
real jobs and land uses. At each year's close, compare the original survey
with the built town, review which families prospered or left and choose the
next public undertaking.

### The last sailing

[Open the interactive dispatch exercise](harbor-gate.html) in a browser.
This is a late-colony test of the design. Its small numbers are tuning inputs.

Twelve households high on the ridge need one ration each of bread and water
at dusk for four dry days. They have 12 bread and 24 water. A ship sails after
the third day's trips with room for 12 wine jars. The cart has three round
trips a day. Bread comes from inside the walls, the spring and ship are below
the same gate. Assume enough stock, tank space and handling time for each trip.

A trip brings four bread rations up, hauls eight water rations up or carries
four jars down. A dock worker can prepare one return load of water per day for
a wine cart. The worker gives up a shift on a different job. Earlier investment
in tiled roofs and tanks can add eight or 24 stored water rations before the
dry spell. Each extra tank costs labor and clay that could have made jars.

| Four-day plan | Shipped by departure with all daily needs met | Bread shortfall if all 12 jars ship and water comes first |
| --- | ---: | ---: |
| Ordinary trips, 24 water at dawn | 0 jars | 12 rations |
| One paired load per day, 24 water | 12 jars | 0 |
| Paired loads, gate closed on day two, 24 water | 8 jars | 4 rations |
| Same closure, paired loads, 32 water | 12 jars | 0 |
| Ordinary trips, gate closed on day two, 48 water | 12 jars | 0 |

The ordinary plan needs nine bread trips, three water trips and three wine
trips. Only twelve fit. With a dock worker, send two bread trips and one
paired load each day until sailing, then three bread trips on day four.
Closing the gate on day two loses a pairing. One extra tank restores the
margin. The prototype chooses the trips. In the colony the player issues
priorities and assigns staff, and the dispatcher should find a viable route.

## What the player sees and hears

**Daily view.** The camera starts above the saddle facing the sea. Time and
the next obligation sit together. A compact line of figures shows free
households, meals ready, drinking days and public funds. Select a figure to
find the worst-served block. Routine deliveries need no alert. Combine repeated
failures into one incident with a location, time left and likely remedy.

**Survey view.** Choose land, roads, water, homes, production, civic works or
defense. During placement, the terrain shows the relevant constraint. A farm
shows soil and harvest labor. A tank shows reachable roofs and overflow. A gate
shows which routes it cuts. Switch to traffic, claims, danger or fire coverage
without losing the current plan. Dotted outlines mark proposed work.

**Inspection.** Select a household, shop or cart. Show occupants, stock,
reserved goods, scheduled work and a single blocking cause. Follow the cause
to the next stop. For example, an oven has flour for one batch. Its next load
waits outside the closed gate. Selecting the load highlights the cart, route
and detour time. Reopen the gate, permit the detour or release another store.
The same panel updates as the cart moves.

**Street view.** Follow the cart at walking height, walk the public paths or
hide the interface for a clean view. Return to the last survey position with
one action. Preserve the clock and selection when changing views. Street sounds
lead the eye to work, a stalled queue or a muster.

**Controls on a Mac.** Two-finger pan, pinch zoom and Q/E orbit. Provide
keyboard equivalents and remapping. Space pauses, 1 and 3 set speed, Escape
backs out of the current tool, F5 and F9 save and load. Support click-to-place
and click-to-finish for every drag operation. Use resizable type, units on
figures, icons plus text or pattern for alerts, reduced motion and captions
for warning sounds. Confirm a load that would discard unsaved progress.

**Learning.** Teach the opening through three jobs that disappear when done.
Connect the granary, house a family and follow a missing delivery. Completing
them early counts. A searchable in-game guide opens directly to a selected
commodity, recipe, legal term or construction requirement. Use plain English
with optional Latin terms.

## Art direction

Aim for realistic, human-scale 3D. Start with one street from the concept
image. A roof should show the direction rain will flow. Wagon wear should
betray the busy road. A full granary has sacks under cover, while a store
awaiting pickup has a queue by the door. Stack amphorae at the quay as the
loading deadline approaches. Keep the same geography at every zoom.

- **Founding.** Survey cord, stakes, carts, temporary cloth shelters, packed
  earth, cut stone footings and a timber landing. Preserve old paths as the
  first sign that people already live here.
- **Settled.** Earthen walls with lime plaster, clay roof tiles, timber
  shutters, painted shop fronts, gardens, olive foliage, stone-lined drains
  and irregular limestone walls. Differentiate old repairs from new work.
- **Prosperous.** Painted temple timbers, shaded porticoes, a paved forum,
  more substantial quays and mosaics where patrons have paid for them.
  Keep everyday workshops legible among the monuments.
- **People and sound.** Clothing, loads and movement distinguish workers,
  fishers, drivers, surveyors and the watch. Use separate walking, carrying,
  loading, resting and assembly motions. Localize the creak of an axle, quern
  stones, a potter's yard, roof runoff and surf. A change in the watch horn
  has a matching caption and map marker.

## The first playable year

A year takes 48 days. Secure housing and food for the founding families,
deliver Rome’s grain and retain seed. Each winter report leads into another
spring unless the families have already abandoned the site. A short seed
reserve at planting reduces each field’s next harvest cap from 144 to 72.
The game retains unused charters and increases the levy by four sacks each
spring, up to 64.

### Original prototype balance for comparison

Use a compressed year of four 12-day seasons. At 1× a day lasts one minute.
Start in spring. The figures below are adjustable game units. The purpose of
the first test is to isolate lost labor from delays on the road.

| Input | Starting value |
| --- | --- |
| Camp pantry | 192 bread rations, drawn at 12 per dusk. This covers days 1–16. |
| Standing field | Harvest on days 13–18. Each farm household gathers six sacks per day, up to 144 sacks for the field. |
| Processing | Mill one sack into one flour batch. Bake one batch into four rations. Give each staffed yard capacity for four batches per day. |
| Obligations | Send 12 sacks to the inland exit by dusk on day 36. Protect 12 more as seed for the next sowing. |
| Opening labor | Try four harvesters, two drivers, a miller, a baker and four builders. Shift the harvesters onto the field when it ripens. |

For a first check, assume immediate transfers and zero spoilage. Run the
processing chain from day 17 at three batches a day. The town eats 576
rations in the year, of which 384 come from 96 sacks. With the seed and
shipment, the required harvest is **120 sacks**. Four harvesters finish with
24 spare. Three gather only 108. Sending a builder to help for the last two
harvest days closes the gap exactly.

Now switch on travel, queues and handling. Use the same crop and labor. Check
whether the player notices a delivery risk before the first missed meal, even
if total grain is sufficient. If the route is too slow, show when starting
the mill earlier or placing a second cart on the route would fix it.

## Godot build order

[The main scene](../src/ui/main.tscn) now launches the colony. The fixed
clock advances 96 ticks per day. The simulation reserves stock when it
dispatches a job, deposits cargo on arrival and settles meals at dusk.
A levy arriving after day 36 stays recorded as freight and earns no credit.
A road cut pauses a stranded job. Reconnection resumes it or dispatches it
from the previous stop if the route changed. The last unserved plan can be
withdrawn while no timber is reserved for it.

| Build | Deliverable | Acceptance check |
| --- | --- | --- |
| Freight | Headless roads, inventories, reservations, travel and arrival | One cart carrying four sacks every six or twelve hours over four days. With 12 initial sacks and 12 consumed at each dusk, the fast route has 28 left and the slow route misses four. Deliveries at dusk precede consumption. |
| One street | Realistic terrain, lots, a store, crews, carts and inspection | Change only the road length. See the delayed delivery and follow the actual cart from overview to street. |
| First year | Construction, households, grain chain, winter, save and reload | Finish the year. Cut a road after pickup, save and reload, reconnect it and account for every sack. Replay the same timed orders at both speeds. |
| Water and assembly | Roof capture, drainage, health, petitions, market, public works and annual review | After a dry spell the lowest reserve is traceable to use, leakage or access. A council promise carries into the next year. |
| Working coast | Herds, crop cycles, crafts, harbor, return loads, stewards and neighbors | Reproduce the five shipping cases above under fixed trip durations. Then test variable journeys, ownership, cash and spoilage. |
| Contested road | Watches, gates, treaties, escorts, levy, tactical orders and recovery | Resolve the same threat by pact or force. Reconcile wages, absences, injury, lost cargo and the first delivery after reopening. |
| Long play | Charter completion, open play, onboarding, accessibility and stress saves | Continue a finished charter. Compare two years on one seed and inspect supply, frame times and memory on the Mac. |

### Simulation contract

Rules live in pure GDScript under `src/sim/`, content in `data/` and input
and presentation under `src/ui/`. Colony owns the 96-tick day. Vicus checks
geometry, Logistics transfers local freight, Levy binds soldiers to families
and Frontier resolves annual obligations. The Council issues commands.
A delivery on the last tick precedes supper and counts toward the day 36
deadline. A cart reservation reduces available stock. Loaded goods belong to
the trip until arrival. If a route is cut, the load waits. A split projects
progress onto the new route. Depletion belongs to the deposit. Even salvaged
ore has to travel back to the yard.

Some actions still use immediate spending checks, including construction
fees, repairs and diplomatic gifts. The ridge convoy resolves daily travel
slots. Regional traders, household service visits and raid contact remain
aggregate calculations. The 3D map shows local freight and military musters.
The longer-term direction above includes further terrain and tactical work.

New saves use `colony-4` in `user://civitas.json`. The day 25 checkpoint in
`user://civitas-autumn.json` is available only for the same settlement and
year. Loading migrates formats 1–3 in memory. Pre-Council colonies receive
a grace period relative to their actual date. A temporary file must pass
validation before replacement. A verified previous slot becomes its
`.bak` recovery file. Player preferences live in `user://colonia-settings.cfg`.
Save data includes the calendar, family IDs, parcels, entrances, remaining
deposits, deliveries in progress, levy kit and unfinished obligations.
The road graph, route caches and rendered geometry are rebuilt on load.

Run [the test suite and both scene playthroughs](../README.md#tests-and-measurement)
after rule changes. The [balance runner](../tools/balance/README.md) compares
the same opening on three difficulties. The [resource check](../tools/check_colony.py)
verifies the export list and data references.

### Performance on Apple Silicon

Target a MacBook Pro with M4 Pro and 24 GB unified memory. The project uses
Godot 4.8, GDScript and a native arm64 macOS export.
[Engine configuration](../project.godot) · [Export preset](../export_presets.cfg)

The 0.6 arm64 export ran two 3,600-frame camera sweeps with 149 sites
and 200 starting households on an M4 Pro, Metal at 1600 × 900 with V-Sync
disabled. Both runs had a median frame time of 6.90 ms. Peak process
footprint was about 1.06 GB.

| Scenario | Average FPS | 95th percentile | Slowest frame |
| --- | ---: | ---: | ---: |
| 3× camera sweep | 144.0 | 7.55 ms | 29.86 ms |
| 12× with 20 road edits | 145.8 | 8.04 ms | 58.83 ms |

The stress run alternated adding and removing a 65 m road every 180 frames.
Edit frames ranged up to 15.12 ms. The two frames above 50 ms ended at dusk
on ticks 1,728 and 1,920. Road and vegetation meshes now retain unchanged
segments and tiles. Service and household calculations after edits still
deserve profiling at the day boundary. These are short, synthetic runs.

The 0.5 arm64 export ran the synthetic `--benchmark-civitas` scenario on
an M4 Pro using Metal at 1600 × 900, with V-Sync disabled. A 200-household
district with 149 sites advanced 120 simulation ticks at 3× in 25.11 seconds.
Across 3,600 measured frames the mean was 143.4 FPS. Median frame time was
6.90 ms, the 95th percentile was 7.56 ms and the slowest frame took 28.24 ms.
macOS reported a peak footprint of 1.13 GB. The run covers a camera sweep
and a day change. Large road edits, long sessions and different display
resolutions need separate measurements.

The 0.4 arm64 export ran on an M4 Pro at 1600 × 900 on Metal.
With 12 households at 3×, the [camera benchmark](../README.md#tests-and-measurement)
averaged 118.4 FPS over 3,600 frames after warm-up. The median frame took
8.34 ms and the 95th percentile took 9.46 ms. The simulation advanced 146
ticks in 30.40 seconds. macOS reported a peak process footprint of 1.01 GB.
This measures the 0.4 summer scene. It excludes startup and does not
establish performance at the larger population target below.

- Aim for 60 FPS at 1600 × 900 internal 3D resolution with 200 households at
  3×. Keep text at display resolution. Treat the 16.7 ms frame budget as a
  benchmark target. Measure the exported app after warm-up in a busy market,
  along a road and at an active gate. Record median and 95th-percentile frame
  times, missed simulation ticks and peak memory over a sustained session.
- Use a modular kit of roofs, walls, doors and street pieces with shared
  physically based materials. Model silhouette detail and use normal and
  roughness maps for surface variation. Batch repeated props and foliage by
  area. Use simpler meshes and fewer shadow casters at distance. Offer render
  scale, shadow range, foliage and crowd detail controls.
  [Godot mesh detail](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html) · [3D performance](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html)
- Cache routes by network revision and vehicle type. Schedule work at fixed
  ticks and interpolate motion between them. A distant cart still occupies
  its route and carries its own stock. Reduce animation work outside the view.
  Verify that hiding all walkers gives the identical end-of-day ledger.
