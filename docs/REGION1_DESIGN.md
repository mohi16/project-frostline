# Region 1 design (P3A)

The Progression update's plan for Region 1: six connected areas, each with its own purpose, joined by heat routes and landmarks, with progression that never waits on a clock. Built in P3 (areas), P4 (gates and objectives), P5 (workshop and equipment), checked in P6 (docs/PROGRESSION_REPORT.md is the measure). Spec 16 architecture, the ledger, heat network, workers and versioned saves stay as they are.

## Map

Play area 90 x 90 m (walls at +-45 m), north is -z, the camp at the centre. Before P3 all content sat in about 35 x 27 m around the camp; the areas below spread it over the whole map. Each area has a **landmark** visible from its approach (a silhouette taller than the trees: tent and smoke, lumber mill, sled and crates on the ice, wind turbine, stone arch), a **salvage site** at the landmark that can be searched from the start, a **survivor** frozen in the ice until heat reaches them, and a **heat route** (relay plots) that opens once the area has been explored.

| # | Area | Where | Landmark | Purpose (distinct opportunity) | Survivor(s) | Salvage find |
|---|---|---|---|---|---|---|
| 1 | Starting campsite | centre | stove, depot, campfire | tutorial: fire, shelter, storage, first relays, first rescue, lumber camp | 3 (existing) | thaw caches (existing) |
| 2 | Northern forest | x -18..10, z -22..-43 | hunter's tent with a lantern | **ancient pines**: 20 wood each, 3x the strikes of a tree; worth it with the reinforced axe and a sled (advanced wood harvesting) | hunter | Hunter's Hut: insulated clothing blueprint |
| 3 | Frozen lake | SW, around (-11, 14.5) | overturned sled and crates on the ice | **sustainable fishing**: ice holes refill; the fishing station opens with the south relay (no surge gate); a rescue on the ice | ice fisher | Overturned Sled: sled blueprint |
| 4 | Logging outpost | E, around (30, -12) | ruined lumber mill, scaffolding, log stacks | **restore the sawmill**: workers turn wood into **planks** (processed wood) for equipment and the pass | logger | Log Pile: reinforced axe blueprint, 24 wood |
| 5 | Research outpost | SE, around (33, 28) | research module, wind turbine, solar panel | **deep cold** (warmth lasts a third as long): a short dangerous trip that recovers the **geothermal regulator** (opens the geothermal station) and a blueprint | researcher | Research Station: geothermal regulator, portable heater blueprint |
| 6 | Mountain pass | W, around (-38, -14) | stone arch between cliffs, ruined shelter | **iron deposits** (advanced minerals) and the **regional completion**: reclaim the pass with the Pass Waystation | two survivors | Pass Shelter: reinforced pickaxe blueprint |

Natural routes: the relay chains follow the open ground between the scattered forest (north from relay 1, east from the far-north relay, south-west from the south reserve fire, south-east from the geothermal station, west from the west reserve fire). Landmarks stand at the end of each route, so the next goal is in view from the last relay.

## Dependencies (no time gates)

```
campfire -> shelter -> relay 1 -> (first rescue) -> lumber camp -> storage expansion        tutorial
                         |-> relay 2 (far north), relay 3 (south)
storage expansion -> reserve fires, geothermal (+ regulator) -> workshop                     opens the paths
relay 3 -> fishing station, south outpost        relay 2 -> north outpost                    economy
search Hunter's Hut  -> forest relays -> hunter                                               exploration
search Log Pile      -> east relay -> sawmill (planks) -> logger
search Overturned Sled -> lake relay -> ice fisher
search Research Station -> regulator -> geothermal -> south-east relays -> researcher
search Pass Shelter  -> west relays -> pass survivors, bunkhouse -> Pass Waystation (iron + planks) = Region 1 reclaimed
workshop + blueprint + materials -> equipment (P5)                                           equipment
```

- **No construction waits for a Cold Surge.** The outposts and the fishing station open from their relays; the geothermal station from storage expansion plus the regulator. Cold Surges stay survival events that test heat and fuel, at 10:00 and every 20 minutes after.
- **No circular equipment dependency.** Planks come from the sawmill, which needs no upgrade; iron comes from the pass deposits, which the worn pickaxe can mine (slowly). Every recipe's materials are reachable before the recipe.
- **Every gate names its reason** in the objective ("Opens after: search the Hunter's Hut").

## Paths after the tutorial (P4)

Once the storage expansion stands, four paths are open at once; the objective recommends one achievable goal and the player can pick another to track (it stays tracked, it does not switch by proximity):

- **Economy:** fishing station, outposts, sawmill and planks, more workers.
- **Exploration:** five salvage sites, each with a find and a new heat route.
- **Equipment:** the workshop and six upgrades (P5).
- **Settlement:** six more survivors (nine in all), beds (outposts, sawmill, bunkhouse), food.

The region ends with the **Pass Waystation**: reached by the west relay chain, built from planks, iron and stone. Completing it shows that Region 1 is reclaimed and the way toward the next region is open, and the objective says the playable content is complete.

## Equipment (P5, summary)

Data-driven (`data/equipment/`), saved with the player, made at the workshop. Six upgrades, each changing play: reinforced axe (fells ancient pines in reasonable time), reinforced pickaxe (iron and stone much faster), larger backpack (36), insulated clothing (warmth lasts twice as long, deep cold becomes workable), portable heater (burns backpack wood to keep the player warm away from heat), transport sled (carries a second load). Costs and payback measured with the headless economy simulation.

## Save compatibility

New gather nodes are spawned after every older id; new plots, survivors and salvage have new ids; old saves load with the new content in its fresh state (tested in `test_region_expansion.gd`). Renamed or removed persistent entities get a save version bump with a migration.
