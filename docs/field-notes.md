# Colony design research

[Game design](design.md) · [Harbor Gate experiment](harbor-gate.html)

The design question is how one settlement can support years of planning,
trade and conflict. This review uses published descriptions of player choices,
dated changes and archaeological evidence. Confidence is high for what a
versioned note says changed, moderate for unversioned wiki behavior. A dated
change describes that release. Private algorithms, current build timings and
the experience of playing an installed copy of Manor Lords remain unverified.

## What gives a settlement depth?

| Player decision | Published observation and source | Design inference for this colony |
| --- | --- | --- |
| Choose a site | Terrain, soil and deposits give sites different advantages. Woodland removal, heavy planting and encroachment can change the value of a site. [Publisher description](https://store.steampowered.com/app/1363080/Manor_Lords/) | Show what a road costs in lost soil, trees and runoff capture before placing it. |
| Divide the land | Roads shape buildable frontage. Plot dimensions affect domestic uses. [Buildings](https://wiki.hoodedhorse.com/Manor_Lords/Buildings/en) | A survey line divides several properties at once. Show roof catchment, access and displaced land uses during the drag. |
| House and employ people | Families contribute labor, switch to building work and lose available workers at muster. Available shelter matters to immigration. [Family](https://wiki.hoodedhorse.com/Manor_Lords/Family) | Put the cost of each new assignment beside the order. A named household can lose a day's pay or miss the harvest. |
| Judge the supply network | The market rework tied capacity to staff and stalls. A later patch restricted workers to the stores they serve. [0.8.024](https://wiki.hoodedhorse.com/Manor_Lords/0.8.024_-_Update_4) · [0.8.050](https://wiki.hoodedhorse.com/Manor_Lords/0.8.050_-_Main) | Trace goods from a hungry household to the last successful handoff. Separate goods in transit from meals ready tonight. |
| Plan the next crop | A simplified annual cycle appears in the FAQ. The later main release distinguishes planting windows and allows a late harvest at declining yield. [FAQ](https://wiki.hoodedhorse.com/Manor_Lords/FAQ) · [0.8.117](https://wiki.hoodedhorse.com/Manor_Lords/0.8.117_-_Main) | Forecast labor peaks. Use a Mediterranean calendar. Let a delayed crew salvage some of its crop. |
| Keep animals or grow food | Pasture, animal care, fertilizer and field recovery interact. [0.8.117](https://wiki.hoodedhorse.com/Manor_Lords/0.8.117_-_Main) | Oxen compete for feed and labor. Stubble grazing and manure repay part of the farm's investment. |
| Invest in a workshop | Surrounding land use affects output and maintenance consumes deliveries. [0.8.050](https://wiki.hoodedhorse.com/Manor_Lords/0.8.050_-_Main) | Show a kiln competing for fuel and clay between tiles for roofs and jars for exports. |
| Decide where money goes | Local wealth and the ruler's funds have different uses. Market supply can move prices. [Development](https://wiki.hoodedhorse.com/Manor_Lords/Development) · [Trade](https://wiki.hoodedhorse.com/Manor_Lords/Trade) | Track what families can afford and what the town can fund. Display the payee, tax and freight for each sale. |
| Specialize and expand | Settlement growth opens specialization choices. Regional deposits encourage exchange. [Development](https://wiki.hoodedhorse.com/Manor_Lords/Development) · [Regions](https://wiki.hoodedhorse.com/Manor_Lords/Regions/en) | Let funded works and their upkeep determine which specialties survive. A dependent landing and inland farms share the town's workforce. |
| Recover from a shock | Weather settings affect crop and fire risks. Water access supports firefighting. [Setup](https://wiki.hoodedhorse.com/Manor_Lords/Game_setup) · [Well](https://wiki.hoodedhorse.com/Manor_Lords/Well) | Fighting a fire consumes actual stored water. A protected reserve buys response time at the cost of daily supply. |
| Build defenses | Gate controls and wall upgrades can be planned individually. [0.8.050](https://wiki.hoodedhorse.com/Manor_Lords/0.8.050_-_Main) | Gate orders change the same paths used by the night watch, carts and refugees. |
| Fight or hire help | Mobilization affects production. Facing, fatigue and morale affect a fight. [Warfare](https://wiki.hoodedhorse.com/Manor_Lords/Warfare) · [Publisher description](https://store.steampowered.com/app/1363080/Manor_Lords/) | Let a player weigh a household levy against a paid escort and an allied contingent. Account for lost work after the fight. |
| Look closer or start again | The guide describes walking through town. Setup supports different pressures, objectives and continued play. [Guide](https://wiki.hoodedhorse.com/Manor_Lords/Beginner%27s_Guide) · [Setup](https://wiki.hoodedhorse.com/Manor_Lords/Game_setup) | Follow a delivery down to the gate. Let the same map support a peaceful building game or a contested road. |

**Version boundary.** The 0.8.126 beta describes revised town walls, relations
between neighboring rulers, trade channels, outposts and migration timing. Its
designer also discusses production previously tied to animation. The enduring
questions for our game are who controls access, who carries a good, and who
pays for the journey. Use an independent simulation clock and make those three
answers visible. [December 23 beta notes](https://steamcommunity.com/app/1363080/announcements/)

## What belongs on this coast?

The following observations concern Cosa and its surroundings. The game uses
an invented settlement. Its crises, grants, council rules, labor costs and
trade schedules are design proposals.

| Archaeological anchor | Consequence for design |
| --- | --- |
| Cosa was founded in 273 BCE on territory taken from Etruscan Vulci. Surveyed streets and agricultural divisions formed part of the project. [Archaeological park](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/) · [Roads and land division](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/rete-viaria-e-centuriazione/) | Put existing farms, paths and rights of use on the founding survey. Show families affected before a boundary moves. |
| Early houses had tiled roofs, earthen walls, yards and rainwater cisterns. Evidence also survives for a shop beside a residence. [Museum of Cosa](https://www.museidimaremma.it/museo/area-archeologica-e-museo-archeologico-nazionale-di-cosa/) · [Houses](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/domus/) | A roof changes stored water. Street access changes earning potential. A plot can support different ways of making a living. |
| Gates in a polygonal stone circuit faced the inland roads and port. A sacred route connected the forum and the high sanctuary. [Walls](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/mura/) · [Sanctuary](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/arce/) | Connect defense, daily traffic and public processions through the same streets. |
| The forum combined public business, assembly and commerce. The basilica and baths belong to later stages of the town's life. [Forum and baths](https://parchiarcheomaremma.cultura.gov.it/siti-musei/parco-archeologico-di-cosa/foro-e-terme/) | Start with an open meeting ground. Reserve monumental building programs for a developed colony. |
| Autumn rains mattered for grain sowing. The harbor developed a wine and fish trade over time. [Republican agriculture](https://onlinelibrary.wiley.com/doi/10.1002/9781444338386.wbeah20007) · [Port excavations](https://archive.archaeology.org/online/features/cosa/) | Give the first summer a harvest problem. Add vineyards, container manufacture and seaborne contracts as the landing grows. |

## What can be verified?

- **Answered from public sources.** Spatial planning, household work, supply,
  civic development and local defense can draw on the same scarce resources.
  The design below those observations is an inference to test.
- **Answered for a small model.** The [four-day exercise](design.md#the-last-sailing)
  tests whether changing water storage or loading a cart on both legs can
  change a viable plan. It abstracts travel into trips and assumes available goods.
- **Open for the Godot build.** Can a player diagnose a stalled delivery from
  the street? Can they recover from a bad first harvest? Does the late town
  meet the [Mac performance target](design.md#performance-on-apple-silicon)?
  These require play sessions and an exported build.

### Replaying the Roman dispatch exercise

The REA 7.2.0 browser captures cover the local Harbor Gate prototype in
Chromium. The source material for Manor Lords above is public documentation.
An independent trip-by-trip calculation matched the prototype's daily planner
for all 24 combinations of storage, staffing, gate closure and priority.

| Capture | Actions and observed result | REA evidence ID |
| --- | --- | --- |
| Laptop, 1280 × 850 | Start with eight jars shipped. Prioritize the ship and four meals go missing. Select 32 water to clear the shortage. Remove the dock worker and eight meals go missing. Raise storage to 48 to recover. Reset restores the original eight-jar plan. Opening the gate ships twelve. | `ev_f9bdaf2c2e55f2597d2ba9d006bb89b61844deb5e465b55e4972d5091128e353` |
| Narrow, 390 × 1460 | Prioritize the ship and expand the cart capacity explanation. The day-four ledger shows the four missing meals. | `ev_bbb924dee02318e9d708d1997925cef5fcb26a2045c2fcbe41445f046d8ac502` |
