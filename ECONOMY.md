# Economy

Rules: [PROJECT_FROSTLINE_SPEC.md](PROJECT_FROSTLINE_SPEC.md) sections 11–15.

Key invariants (enforced by tests from the phase that introduces them):

- Amounts are integer milli-units (1 wood = 1000); per-tick remainders are carried and saved.
- Transactions resolve explicitly (accepted/rejected, fulfilled/unmet); stocks are never clamped.
- Conservation: `stored + reserved + carried + held_by_workers + dropped_caches = start + produced - consumed - documented_losses`.

## Gathering and storage (Phase 2)

Sim tick rate: 10 Hz. All values below live in `data/` and are initial test values.

- `ResourceLedger` (`sim/economy/`) is the only place amounts change: `produce` (gathering) and `transfer` (deposit). Inventories: `player` (backpack, 12 units total) and `storage` (60 wood / 40 stone / 40 food, starts with 20 food).
- Gathering = production; depositing = transfer. A gather's rejected part stays in the node; a deposit's rejected part stays in the backpack.
- Deposit: one unit every 0.08 s while within 2.5 m of storage.

| Node | Resource | Yield / cycle | Cycle | Holds | Regrowth |
|---|---|---:|---:|---:|---:|
| Tree | wood | 2 | 2.0 s | 8 | 2 / min |
| Rock | stone | 2 | 2.5 s | 6 | 1 / min |
| Forage bush | food | 1 | 1.5 s | 3 | 1 / min |

Gather reach: 2 m (centre to centre). Regrowth is integer milli-units per tick with the remainder carried, so a minute of ticks adds exactly the per-minute rate.

*Since the gathering redesign (below), only the forage bush still uses yield/cycle; trees and rocks are harvested with tools.*

## Tool harvesting (gathering redesign)

Trees and rocks are no longer gathered automatically. The player holds the tool input (left mouse, Space, gamepad right trigger) next to one; forage stays automatic and pauses while the tool is in use. Values in `data/tools/` and `data/gather_nodes/`.

| Tool | Damage | Swing | Well-timed window | Well-timed damage |
|---|---:|---:|---:|---:|
| Worn axe (trees) | 1.0 | 0.8 s | last 0.25 s of the swing | x1.5 |
| Worn pickaxe (rocks) | 1.0 | 1.0 s | last 0.25 s of the swing | x1.5 |

| Node | Holds | Pieces | Durability | How it breaks | Held swings / time | Timed taps |
|---|---:|---:|---:|---|---:|---:|
| Tree | 8 wood | 4 logs of 2 | 10 | Falls once the damage for every piece it holds is reached; all logs drop along the fall line | 10 / 7.2 s | 7 / 4.8 s |
| Rock | 6 stone | 3 fragments of 2 | 7.5 | One fragment cracks off every 2.5 damage | 8 / 7.0 s | 6 / 5.0 s |

- **Same effective rate as before for a relaxed player:** holding the button gives 8 wood in about 7 s at the tree (old automatic gathering: 8 wood in 8 s) and 6 stone in about 7 s (old: 7.5 s). Well-timed taps are about a third faster; nobody has to tap.
- **Timing:** a fresh press inside the window queues a well-timed swing; a press before the window forfeits the bonus for that swing, so mashing gains nothing. A swing is never faster than the tool allows (the simulation enforces a per-actor cooldown with one tick of slack).
- **Drops are simulation state:** every piece that breaks off becomes a ground drop, a ledger inventory created by production at that moment (`Harvesting`, `sim/economy/harvesting.gd`). Resources never come from animations: an interrupted swing or tween changes nothing, and the visuals only show what the simulation already did.
- **Collecting:** walk within 1.3 m of a log or fragment: one unit every 0.06 s goes into the backpack (a transfer, not production), under the same no-softlock limit as gathering. What does not fit stays on the ground.
- **Uncollected drops** stay where they landed until collected, never decay, and are saved. A new game starts with two storm-felled logs (2 wood each) next to camp.
- **Regrowth:** an empty tree is a stump with a sapling and an empty rock is rubble; either can be harvested again once one piece (2 units) has regrown. A partly regrown node holds and takes damage for fewer pieces, so yield per swing stays the same.
- **Workers (Phase 8)** use the same `Harvesting.strike` and `collect` commands, so the rules cannot differ.
- Saves: node damage and broken state, drops, fall directions and swing cooldowns are saved; saves from before the redesign load as undamaged nodes with no drops.

## Construction (Phase 3)

| Building | Cost | Effect now | Opens when |
|---|---|---|---|
| Campfire | 8 wood | Heat source (Phase 5A) | New game |
| Basic shelter | 24 wood, 8 stone (7D; was 12/4) | Warm respawn point (Phase 4), needs 1 heat (5A); housing in Phase 8 | Campfire complete |
| Storage expansion | 15 wood, 5 stone | Storage +40 wood, +20 stone, +20 food | Shelter complete |

- Each active site is a **reserved** ledger inventory capped at its cost. `transfer` cannot take from it; only `release` (cancel refund) and `consume` (completion) can. Over-delivery is rejected and stays with the player.
- Completion consumes the delivered materials (`total_consumed`). Conservation now reads `stored + reserved + carried = start + produced - consumed`.
- **Cancel** (hold C / gamepad B for 1 s at a site): refunds everything delivered, storage first, overflow to the backpack. All or nothing: if storage plus backpack cannot hold the whole refund, nothing moves and the site says "No room to refund". The site stays open with nothing delivered. No cancellation cost.
- **Storage step** (at the depot): deposit what active sites do not need, then pick up from storage what they still need. The backpack therefore keeps construction materials when passing storage.
- **No-softlock rule:** the player never gathers more of a resource than active sites still need plus free storage for it. Every carried unit can always be delivered or deposited. The HUD says "<resource> storage is full" when this stops gathering.
- Softlock check for the first shelter: shelter needs 32 units (7D; 16 before) with a 12-unit backpack, so partial deliveries are required and supported. Sites accept materials directly, so storage capacity never blocks building. Nodes regrow and manual gathering is always available.

## Survival and death (Phase 4)

Values from spec 9, all in `data/balance/default_balance.tres`. The weather multiplier comes from the current weather state (Phase 6A, below).

| Zone (decided by the game from positions) | Warmth per second |
|---|---:|
| Exposed | -1.0 x weather x region x insulation |
| Thawed ground inside the frost line (5B) | +1 |
| Near a heat source (stove or campfire within 3 m) | +8 |
| Shelter, not heated | 0 |
| Shelter on thawed ground (5B) | +8 |

- Unheated, normal weather, starting clothes: warmth 100 -> 0 in **100 s** (Phase 4 balance check, required 90-120 s; tested).
- At zero warmth health drops 2/s (death about 50 s later). Out of exposure with warmth above zero, health recovers 1/s (not in the spec; added so damage is never permanent).
- Clothing: starting clothes 1.0, winter coat 0.8, insulated coat 0.6, never below 0.4. The coats exist as data; how the player gets them arrives with equipment (Phase 12).
- Heat sources: the campsite stove (3 m, always on, no fuel: the permanent emergency warm spot) and network sources from Phase 5A on.
- **Death:** everything carried drops where the player fell, minus 25% per resource (integer milli-units, the remainder stays in the pack). The loss is recorded in `total_lost`. Respawn with full health and warmth at the last used warm shelter, or at the campsite before that. Storage, buildings and reserved site materials are untouched.
- **One pack:** a new death that drops something replaces the old pack (its contents count as a documented loss). Dying empty-handed keeps the old pack.
- **Pickup:** walk within 2 m of the pack; it follows the same no-softlock limit as gathering, and disappears once empty.
- Conservation now reads `stored + reserved + carried + dropped pack = start + produced - consumed - documented losses`.

## Heat network (Phase 5A)

`sim/heat/heat_network.gd`, recomputed every tick from finished buildings (spec 11 formulas).

| Building | Heat | Notes |
|---|---:|---|
| Campfire | +2 capacity | Burns 1.5 wood per heat of actual output per minute from storage; out while storage has no wood. Zone 8 m. |
| Geothermal station | +6 capacity | No fuel; on the hot spring. Zone 10 m. |
| Heat relay | -0.5 | Upkeep 0.05 heat per metre of radius (10 m). Extends the frost line when its centre is inside a heated zone. |
| Basic shelter | -1 | Residential priority. |
| Campsite stove | - | Personal warm spot only (3 m), not part of the network. |

- `demand = (connected building needs + relay upkeep) x weather demand multiplier` (Phase 6A). Buildings outside the frost line are unheated and not counted.
- Overlapping zones (checked in 6A, tested): a building's demand is counted once (it belongs to one zone), every relay pays its full upkeep even where it overlaps another zone, and each source keeps exactly its own capacity. Overlap never adds demand or capacity.
- A lit campfire with nothing to heat holds its 8 m zone while burning no wood. Phase 6B retains this demand-based fuel rule (spec 11), with no idle burn. Relays always pay upkeep. Additional campfires also cost construction materials and only light while storage has fuel.
- Sources follow demand: free heat (geothermal) first, then fuel sources up to capacity. So a 3-heat camp burns 4.5 wood/min and a camp with geothermal burns none (both tested).
- Fuel burn is integer milli-units per tick with the remainder carried: 1 heat for 1 minute burns exactly 1500 milli-wood (tested).
- **Shortage rule:** zones are heated whole, in order of priority (residential 0, food 1, production 2, zones without buildings last), then depth (inner first), then id. A zone also needs every zone between it and its source. What does not fit stays unheated, so empty outer relay zones go first and shelters last.
- **Fuel reserve:** once a fuel-burning source is built, the storage step tops storage up to 10 wood before anything else and never hands construction wood below it.
- Player warmth reads the network: heated = inside a heated zone; near = within 3 m of a lit source or the stove; a shelter is warm only if the network heats it.

## Frost line, thaw and discoveries (Phase 5B)

- Every heated zone has a thaw level 0..1: it rises over **8 s** while heated and falls over **20 s** (spec: about 20 s) while cut or after its source goes out. Its thawed ground is the circle of radius x level, so lost ground shrinks back toward the zone centre and returns the same way when heat comes back.
- Thawed ground is what counts: the player's heated area, a shelter's warmth, and whether a heat-needing building works ("FROZEN - needs heat" otherwise). Fuel and allocation still follow the heat network exactly as in 5A.
- Walking speed by terrain: deep snow **0.8x**, thawed ground **1.0x**, revealed old road on thawed ground **1.15x** (spec 2.1), multiplied once by current weather's movement factor (6C). `Simulation.movement_multiplier(point)` is the one place this is decided.
- First thaw reveals, permanently: four supply caches (geothermal zone, both north relays, south relay; 13 or 24 units each) and the old road east, segment by segment as the frost line reaches each middle. Cache contents become resources when collected (counted as production), under the no-softlock limit.

## Weather (Phase 6A)

`sim/weather/weather.gd`, data in `data/weather/`. Seeded (`Balance.weather_seed`), fixed-tick, saved (seed and RNG state as strings).

| State | Warmth loss | Heat demand | Lasts | Can follow with | Not before |
|---|---:|---:|---|---|---|
| Clear | 0.75x | 1.0x | 90-180 s | Snowfall | - |
| Snowfall (start) | 1.0x | 1.0x | 90-180 s | Clear, Heavy snow | - |
| Heavy snow | 1.5x | 1.2x | 60-120 s | Snowfall, Blizzard | 5:00 |
| Blizzard | 2.5x | 1.5x | 45-90 s | Heavy snow | 15:00 |
| Cold Surge | 4.5x | 2.0x | 180 s | Interrupted regular weather resumes | Scheduled at 10:00 |

- Warmth-loss multipliers are the spec 9 table; heat-demand multipliers for regular weather are not in the spec and are initial test values (Cold Surge 2.0 is from spec 10).
- Durations are whole ticks rolled between the bounds; a state lasts exactly that long.
- Weather reaches gameplay in one place only, `Simulation._apply_weather()`, which copies current exposure/heat multipliers and caches the movement factor every tick and after loading. Movement is terrain x cached weather, only in `Simulation.movement_multiplier`. Nothing else multiplies by weather, so effects cannot double. Recovery near fires (+8/s) is not affected by weather.

## Weather presentation and wind (Phase 6C)

| State | Movement factor | Snow intensity (0..2) | Fog density | Wind bed (dB) |
|---|---:|---:|---:|---:|
| Clear | 1.0 | 0.0 | 0.010 | -80 (silent) |
| Snowfall | 1.0 | 1.0 | 0.016 | -34 |
| Heavy snow | 0.95 | 1.45 | 0.024 | -27 |
| Blizzard | 0.90 | 1.85 | 0.032 | -22 |
| Cold Surge | 0.85 | 2.0 | 0.038 | -19 |

- Values live in `data/weather/*.tres`. Fog, wind and snow are presentation only. The wind movement factor is separate from exposure and demand and is applied once; deep snow in a surge is 0.8 x 0.85 = **0.68x** base speed. Clothing and warmth do not change this factor.
- Two fixed particle pools cap falling snow at 1000 flakes. Weather fades their material opacity and drift; it does not repeatedly rebuild the pools. Each scene gets its own fog/overlay resources so presentation cannot modify shared definitions or another instance.
- Procedural wind uses one cached PCM loop with a blended seam. Cue playback ducks wind by 6 dB. Audio cues follow warning/start/end signals; loading a snapshot does not recreate old events. Real audio balance still requires listening.
- CI after 6C movement changes: all 11 plots in **837.0 s**, zero deaths; warning-only stockpile plus both reserve fires still **98.0 s**, zero deaths. This is a bot result; human pacing belongs to Phase 7.

## Cold Surge preparation and recovery (Phase 6B)

- `ColdSurge` advances only on sim ticks: first warning at 420 s, arrival at 600 s, end at 780 s. Later arrivals are 1200 s apart until progression can set intervals. The weather definition supplies duration and multipliers; balance supplies warning, arrival, recurrence and chilled values.
- During warning and event, the storage step deposits fuel up to **30 wood** and only withdraws construction wood above that reserve. Backpack deliveries still work directly. The ordinary **10-wood** reserve returns after the event.
- Two reserve campfires (8 wood each) open after storage expansion. North and south outpost shelters (24 wood + 8 stone each since 7D) open after their relay *and* the first Cold Surge (since the gathering redesign). The fully expanded map needs **4.5 heat normally / 9 during the surge**. Campfire + geothermal provide 8 capacity; both reserve fires raise it to 12. Geothermal remains free and supplies output first.
- The warning recommends fuel and reserve fires for expansion. Actual demand and capacity stay visible in the heat panel. A small settlement with geothermal can already withstand the event; Phase 7 owns the pressure/pacing calibration.
- Actual frozen consumers and zones that lose thawed ground are recorded once each during the surge. After a surge that froze consumers, settlement recovery productivity is **0.5 for exactly 120 s**. This hook applies to future workers in Phase 8, not the player. A prepared settlement incurs no chilled penalty; losing empty territory alone also incurs none. The last affected-building/zone count stays visible with instructions to add heat/fuel; normal heat and gradual thaw restore buildings automatically.
- No resources or buildings are deleted by the event. Ordinary exposure/death rules still apply to a player who stays outside; the fuel-free campsite stove and shelters remain emergency refuge. Survivor retreat and survivor safety are implemented with population in Phase 8; equipment repair waits for Phase 12.
- Tests cover a 3-heat representative settlement and the actual expanded map, including preparation, shortage/refreeze, refuelling, automatic thaw, resource conservation and saves made during warning, surge and chilled recovery. Human preparation speed remains a Phase 7 playtest check.
- CI movement bot: from an already expanded camp with zero stored wood at the warning, manual gathering, carrying and delivery stockpiled 30 wood and completed both reserve fires in **98.0 s**, with **zero deaths** (180 s available). This is an efficient bot, not a human pacing result.

## Measured manual rates (Phase 3, bot with real movement input)

From `tests/game/test_campsite_playthrough.gd`: a bot plays the real scene through the movement actions, at fixed 60 fps. It is an optimal player (straight lines, no hesitation), so humans will be slower.

| Metric | Spec target | Measured | |
|---|---|---|---|
| First resource | < 10 s | 3.6 s | OK |
| First construction (campfire) | < 1 min | 12.1 s | OK |
| First shelter | 2-3 min ("warm" needs Phase 4) | 35.6 s | Too fast |
| Storage expansion done | - | 69.5 s | - |
| Wood round trip (12 units, gather + carry + deposit) | 25-40 s | 17.8-23.4 s | Too fast |
| Effective manual wood rate | 18-29 /min | 36.1 /min | Too fast |
| Stone round trip / rate | - | 19.9-29.3 s / 30.2 /min | - |

Why faster than spec:
1. No deep-snow slowdown yet: the spec's 0.8x outside the frost line arrives in Phase 5B. That alone brings a wood trip to about 20 s.
2. The guaranteed campsite trees are 8-11 m from storage; the spec's round trip implies roughly 15-25 m.
3. The bot never hesitates or explores.

Phase 4 re-run with a bot that walks to the nearest fire below 35 warmth and stays until 95: same numbers, **0 s spent warming, 0 deaths**. Storage sits inside the campfire's heated zone and the start trees are 8-11 m out, so a gather trip costs about 20 warmth and unloading warms the player up again. In fixed normal weather on the 90 m placeholder map even the farthest corner is roughly a 36 s round trip (about 36% warmth): costly, never fatal. Weather (Phase 6: blizzard about 40 s, Cold Surge about 22 s of warmth) and deep snow (Phase 5B) are what make distance a hard decision.

Not changed now: spec section 18 puts Region 1 tuning at the Phase 7 gate, with human playtests. Candidate levers then: move the guaranteed trees farther out, lower tree capacity, or raise the shelter cost.

## Phase 7B balance checks and Region 1 tuning

Measured by `tools/balance_checks.gd` (run: `godot --headless --path . res://tools/balance_report.tscn`; asserted by `tests/game/test_balance_checks.gd`) with the efficient scripted player from a new game to 16:00 (first surge 10:00-13:00 plus the recovery window).

**Tuning applied (spec 13/14 "initial test values"):**
- Geothermal station opens only after the first Cold Surge has passed (`requires_surges = 1`) instead of after the storage expansion. Before: built at 4.6 min, which made the first surge trivial and wood heating negligible.
- Geothermal cost 25 wood / 15 stone -> **20 wood / 10 stone**, so an efficient player finishes it inside the 10-15 min window after 13:00.
- Heat relays (north, south) open after the shelter instead of after geothermal: territory and the first buried cache arrive in the campfire era.

| Spec 14 check / pacing | Before 7B | After 7B | Target |
|---|---:|---:|---|
| Max identical gathering for an early building | 0.5 min* | 0.52 min | <= ~2 min |
| Pre-geothermal heating share of wood income | 6.1% | **20.9%** | 15-30% |
| Prepared player: frozen buildings in the first surge | none | none | none |
| Player ignoring the warning: recovery after the surge ends | 0 s (nothing lost) | **16.8 s** (fuel ran out; shelter and outpost froze; 4 zones lost) | <= 3 min |
| First resource / first construction | 3.9 s / 12.7 s | 3.9 s / 12.7 s | < 10 s / < 60 s |
| Warm shelter | 106 s | 106 s | 2-3 min |
| First buried cache | 284 s | 286 s | 3-5 min |
| Warning / first surge | 7:00 / 10:00 | 7:00 / 10:00 | ~7 / ~10 min |
| Geothermal | 4.6 min | **14.6 min** | 10-15 min |

\* the first probe let construction plots take part of the load; the probe now gathers with the game's cycle and yield rules and unloads at storage only.

Recovery is measured against what worked **when the surge was announced** (spec: "pre-surge production"): an over-expanding player can already be short before the surge arrives.

**Efficient player vs humans:** the scripted player walks straight lines without hesitation. Measured early-game round trips in snow: wood 18.4-19.0 s (38.7/min), stone 18.6-28.7 s (32.6/min), against the spec's 25-40 s and 18-29 wood/min for manual play. Humans are expected to be about 1.3-1.5x slower, which lands in the spec bands; warm shelter (106 s for the bot) likewise. The tests therefore assert upper bounds for pacing, plus both bounds for the scheduled warning, surge and geothermal. Human pacing is checked at the Phase 7 playtest gate (`docs/PLAYTEST.md`).

## Gathering redesign: re-measured (2026-12-06)

Same tools as 7B (headless runner, relaxed player: holds the tool, never taps for timing; physics bot through the real input).

| | Before redesign (7C) | After redesign | Target |
|---|---:|---:|---|
| Wood round trip / rate (early-game snow) | 18.4-19.0 s / 38.7 per min | 14.7-26.2 s / 35.0 per min | 25-40 s / 18-29 per min (manual) |
| Stone round trip / rate | 18.6-28.7 s / 32.6 per min | 20.4-31.5 s / 28.8 per min | - |
| First resource / first construction | 3.9 s / 12.7 s | 0.8 s (start logs) / 12.9 s | < 10 s / < 60 s |
| Warm shelter | 53.5 s | 53.9 s | 2-3 min |
| Pre-geothermal heating share | 30.2% | 24.7% | 15-30% |
| Geothermal | 883.5 s | 819.2 s | 600-900 s |
| Prepared player in the first surge | nothing lost | nothing lost | nothing lost |
| Player ignoring the warning | outpost frozen, 1 zone lost, recovered 6.7 s | 2 zones lost (relays 1 and 3), recovered at once | loses something, recovers <= 3 min |

Physics bot (real input and collisions): all 11 plots by 921 s with 0 deaths; surge preparation (30 stored wood and both reserve fires) in 79 s of the 180 s warning; round trips wood 32.9 per min, stone 22.1 per min.

Effective rates moved about 10% toward the spec's manual bands; the efficient scripted player is still faster than the bands, as before (humans expected 1.3-1.5x slower).

**Level gating changed with it:** the outpost shelters now open after the first Cold Surge (`requires_surges = 1`, like geothermal). With the scripted player finishing every pre-surge plot by about 6 minutes, the fully expanded camp needed 9 heat during the surge against 6 from the campfire and both reserve fires, so even a prepared player had to lose a building. Before the surge the camp now needs 5 during the surge against 6. **The scripted "ignores the warning" player** now skips the reserve campfires until the surge has passed (they are the preparation the warning recommends); it used to build them as ordinary plots, which made it a prepared player by accident.

**Scripted-player fixes found while re-measuring** (not game rules): stay at a plot until everything carried that it needs is delivered; carry fuel wood all the way home instead of turning back when a plot takes a unit on the way; only fetch leftover logs when they are about as close as the nearest standing tree (within 10 m extra); hold the tool only when the wanted node is the target, and step round the far side of a neighbour otherwise; finish unloading at storage before heading out again, and unload there when the pack is full of things the current plot does not need.

## Phase 7D: Region 1 pacing (2026-12-06)

After the gathering redesign every check passed, but the efficient player reached the first warm shelter in 54 s (about 70-80 s at human speed) against the spec's 2-3 min. Changes:
- **Basic shelter 12 wood / 4 stone -> 24 wood / 8 stone** (one more pack trip). Outposts use the same building.
- **Heat relay 20 wood / 15 stone -> 16 wood / 12 stone**, so the first relay (and with it the first buried cache) stays inside 3-5 min despite the later shelter.
- The pacing test now checks player-paced milestones on both sides: scripted time x 1.4 (midpoint of the 1.3-1.5 human estimate) must be inside the spec window. The old upper-bound-only test let the 54 s shelter pass.

| | After gathering redesign | After 7D | x1.4 (human estimate) | Target |
|---|---:|---:|---:|---|
| First resource / construction | 0.8 s / 12.9 s | 0.8 s / 12.9 s | 1 s / 18 s | < 10 s / < 60 s |
| Warm shelter | 53.9 s | 90.6 s | 127 s | 2-3 min |
| First buried cache | 148.3 s | 159.5 s | 223 s | 3-5 min |
| Heating share before geothermal | 24.7% | 21.8% | | 15-30% |
| Geothermal | 819.2 s | 824.8 s | | 10-15 min |
| Prepared / ignoring player in the surge | nothing lost / 2 zones lost, recovered at once | nothing lost / 2 zones lost, recovered at once | | nothing lost / recovers <= 3 min |
| Max identical gathering for an early building | 0.57 min | 0.69 min | | <= ~2 min |

Round trips are unchanged by costs (wood 35.0, stone 28.8 per min for the scripted player; about 25 and 21 at human speed, inside the spec's 18-29 wood band).

## Population and food (Phase 8A)

`sim/population/population.gd`; values in `data/balance/` (Population group) and `BuildingDef.housing`.

- **Survivors** are frozen in the ice at fixed points and revealed by the thaw like caches (`ThawDiscoveries` points). Region 1 has three: far north (freed by the far-north relay), south (south relay) and by the spring (geothermal, after the first surge).
- **Rescue** (walk within 2 m, automatic, after delivery in the interaction priority) needs a free bed and stored food for 2 minutes of the grown settlement (settlers + newcomer + player, 2 food/min each). Otherwise the survivor waits and the label says what is missing.
- **Housing:** basic shelter 2 beds (outposts are shelters too). Frozen (paused) shelters still count as beds in 8A.
- **Eating:** 2 food per person per minute from storage, exact over a minute of ticks (remainder carried). The player counts once anyone has joined. It is consumption in the ledger (`total_consumed`) and its own flow category (`eating`), never fuel.
- **Shortage:** while storage cannot cover what is due, settlement food efficiency falls linearly from 1.0 to 0.5 over 180 s and recovers at the same speed once fed. At the floor the settlement is *starving* (workers stop in 8B). Nobody dies of a shortage, nobody leaves.
- Settlers have no jobs yet (8B), so in 8A a rescue costs food without producing anything; the first workers come next.
- Pacing (spec 14, first survivor 4-6 min): the far-north relay is built at about 235 s by the scripted player, about 5.5 min at human speed.

## Workers (Phase 8B)

`sim/population/workforce.gd` (who works, state, productivity), `game/workers/` (the physical work); values in `data/balance/` (Workers group), `data/professions/` and `BuildingDef.worker_slots / profession / work_radius`.

- **Lumber camp:** 25 wood / 10 stone, heat demand 1 (priority 2), 1 lumberjack slot, works trees within 16 m. Opens after relay 1.
- **Jobs:** idle settlers take free slots automatically, in join order.
- **Work loop:** claim the nearest free standing tree in range (one worker per tree) -> walk (0.75x player speed, same ground and weather multipliers) -> chop with the axe through `Harvesting.strike` at the worker's productivity -> collect the logs it felled (never the player's or the storm-felled ones) into its own ledger inventory (carry 8) -> carry to the nearest depot -> unload (0.15 s/unit). Production happens once, when a piece breaks off, exactly as for the player.
- **Productivity:** base 0.16 x (food efficiency x chilled recovery, bounded to 0.1-2.0). Starving or an unheated camp is a state with 0 output: the worker stands still and keeps its load (resumes and delivers it once working again). Full storage: it waits at the depot with its load. A label over each worker says what it does or why it stopped (chopping, carrying, storage full, hungry, too cold, no trees in range).
- **Measured** (`tests/game/test_workers.gd`, physics scene, 5 min from employment): **8.0 wood/min** delivered plus carried, including walking and unloading (spec 12: 6-10). Delivered alone moves in whole 8-unit trips, too coarse to tune on. Base 0.4 gave about 15/min; walking speed barely moves the rate because chopping dominates the round trip.
- **Third reserve fire** (west, after storage expansion): the camp's heat demand would otherwise cost the prepared player a building in the first surge.

Spec 14 checks after 8B (headless runner, `tools/balance_report.tscn`): warm shelter 90.4 s, first cache 159.1 s, heating share 24.8%, geothermal 838.6 s, max identical gathering 0.69 min; the prepared player loses nothing in the surge; the player who ignores the warning loses relays 1-2 and the lumber camp freezes, all recovered at once. Physics bot: all 13 plots by 973.7 s, 0 deaths.

## Fishing and workers in the cold (Phase 8C)

Data: `data/gather_nodes/fishing_hole.tres`, `data/tools/starting_rod.tres`, `data/professions/fisher.tres`, `data/buildings/fishing_station.tres`, `outdoor_productivity` in `data/weather/`.

- **Frozen lake** south-west of camp (centre -11, 14.5) with two ice holes. A hole is a tool node like a rock: 8 food, 4 pieces of 2 food, durability 8, refills 6 food/min. Everyone starts with an ice rod (swing 1.1 s), so the player can fish by hand: the manual way out of a food shortage.
- **Fishing station:** 15 wood / 10 stone, heat demand 1 (priority 2), 1 fisher, works holes within 10 m. Opens after the south relay **and the first Cold Surge**: before the surge its demand would push the prepared player's surge demand to 9 against 8 capacity.
- **Fisher** (same work loop as the lumberjack, base productivity 0.16): **measured 9.1 food/min** (delivered plus carried, physics scene, 5 min). Four eaters need 8/min, so one fisher leaves a small surplus (spec 14 check, Phase 9: one fisher feeds 3-5).
- **Weather** scales outdoor productivity, inside the bounded modifiers: clear / snowfall 1.0, heavy snow 0.85, blizzard 0.6, Cold Surge 0.25 (spec 10).
- **Cold Surge:** a worker standing beyond the frost line shelters (state, 0 output) at the nearest finished shelter until the surge ends; during a surge only nodes on thawed ground are claimed. The lake lies beyond the south relay's thaw, so the fisher shelters during surges unless the south reserve fire thaws its hole.
- **Stopped workers** (starving, workplace unheated, sheltering) first carry what they hold to storage, then stand still or shelter.

## Economy simulation, step 2 (Phase 9A)

`tools/headless_run.gd`, `tools/balance_checks.gd`. Archetypes (spec 15 step 2): **prepares** (efficient), **ignores_warning**, **casual** (walks at 0.7x), **ignores_heating** (never fuels, ignores the warning), **stockpiles** (keeps storage wood at 75% once the shelter stands). Every scripted player rescues a survivor as soon as one can join, keeps 1-3 minutes of food in storage (forage or fish), and builds a workplace only when a settler is free. Phase 9B adds **automation_heavy** (takes materials from storage instead of gathering, waits by a fire when nothing is open) and **over_recruits** (housing first, food only to make the next rescue possible). Measured to 960 s: automation-heavy utilization 86%, food shortage 26%; over-recruiter utilization 58%, food storage empty 37% of the time, still 0 deaths (spec 14: no death spirals).

**50 workers (Phase 9B, `tests/game/test_worker_stress.gd`):** simulation tick 0.28 ms mean / 0.45 ms p99 (budget 2 ms), all workers' game-layer step 0.81 ms mean / 1.57 ms p99. Before 9B's fixes: tick 1.34 ms (the HUD rebuilt itself inside the tick on every ledger change) and worker step 7.96 ms (50 idle workers rescanning every node and re-sorting every drop each frame).

Run through the first surge (780 s), per archetype:

| | prepares | ignores_warning | casual | ignores_heating | stockpiles |
|---|---:|---:|---:|---:|---:|
| First survivor | 240.9 s | 240.9 s | 248.5 s | 291.3 s | 235.5 s |
| First worker | 329.1 s | 329.1 s | 343.9 s | 326.2 s | 294.2 s |
| Worker utilization | 79% | 27% | 73% | 27% | 84% |
| Heat short | 12% | 42% | 15% | 44% | 10% |
| Food shortage | 13% | 11% | 8% | 4% | 14% |
| Deaths / invariant breaks | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |

Spec 14 Phase 9 checks: first survivor 240.9 s (x1.4 = 5.6 min, target 4-6), first automated worker 329.1 s (x1.4 = 7.7 min, target 6-9); one fisher (9.1 food/min) feeds 4.6 people (target 3-5). Production upgrades do not exist yet, so their payback check waits for them. Phase 7 checks unchanged: warm shelter 90.4 s, first cache 159.0 s, heating share 24.6%, geothermal 865.4 s, prepared player loses nothing, ignoring player recovers at once. Physics bot: all 14 plots by 1031.9 s, 0 deaths.

**Findings:** before the reserve fires the lumber camp competes for the campfire's 2 heat (fixed for the prepared player by opening the west reserve fire after the shelter; players who ignore heat keep a mostly idle worker). Food is the next pressure: with one settler and the player eating 4/min before the fishing station, every archetype spends 8-14% of the run in a food shortage even while foraging. The fishing station opening only after the first surge is the likely lever; watch it in the playtest notes before changing it.

## Backpack 24 and shelter 30/10 (QOL-C, 2026-12-06)

Playtest 1 found the 12-unit backpack too small (FB-06); the QOL plan doubles it to 24 as a provisional change, to be re-evaluated in later balancing. With 24 alone, the warm shelter came at 75.7 s (106 s at human speed, under spec 14's 2-3 min) because the 24 wood / 8 stone shelter now takes one trip. Shelter variants measured with the 24 backpack (headless, prepared player):

| Shelter | Warm shelter | x1.4 | First survivor | x1.4 | First worker | Geothermal | Heating share |
|---|---:|---:|---:|---:|---:|---:|---:|
| 24 / 8 (old) | 75.7 s | 106 s | 200.8 s | 281 s | 314.2 s | 828.0 s | 23.5% |
| 32 / 10 | 87.6 s | 123 s | 261.0 s | 365 s (over) | 304.8 s | 834.0 s | 21.1% |
| 32 / 8 | 86.5 s | 121 s | 205.4 s | 288 s | 336.0 s | 878.9 s | 24.5% |
| **30 / 10 (chosen)** | 87.0 s | 122 s | 235.7 s | 330 s | 317.1 s | 854.6 s | 25.1% |

Chosen: **basic shelter 30 wood / 10 stone** (outposts are shelters too); every spec 14 check holds, with geothermal furthest from its 15-minute limit. Round trips: wood 35.1/min (unchanged, wood comes from nearby trees), stone 19.9/min (was 28.8): 24 stone per trip empties the nearby rocks (6 each, regrowing 1/min), so trips reach farther rocks. The physics bot's stone round-trip probe shows the same (one trip took 1095 s searching for standing rocks); re-evaluate stone supply near camp in the next balancing pass.

## Region 1 expansion, P3A (2026-12-06)

Layout and dependencies: docs/REGION1_DESIGN.md. Numbers here are the data as built in P3A; P4-P6 tune them.

- **New gather nodes** (spawned after every older id): 10 ancient pines (`old_pine`: 20 wood in 5 logs, durability 30, regrow 2/min; a tree is 8 wood, durability 10), 6 trees by the logging outpost, 6 mineral deposits at the pass (`granite` in P3A: 16 stone in 4 pieces, durability 24; become iron deposits in P3B). With the worn axe an ancient pine takes 3x a tree's strikes for 2.5x the wood: the reinforced axe (P5) is what makes them worth it.
- **Salvage sites** (surface caches, searched from 3.2 m): Hunter's Hut 6 wood + 8 food, Log Pile 24 wood, Overturned Sled 6 food + 4 wood, Research Station 8 stone + 4 food, Pass Shelter 10 stone + 6 wood. Supplies count as production when taken (like caches).
- **Heat routes:** 10 relay plots (16 wood / 12 stone, 0.5 heat upkeep each, 10 m reach). An area's route opens once its salvage site is searched; the south-east route needs the geothermal regulator. Every area relay adds demand, so pushing into the map is a heat decision: one campfire cannot carry the shelter plus three relays (tested).
- **New buildings:** Logging Outpost (restored, 18 wood / 12 stone, 2 lumberjack slots, 2 beds, 1 heat), Bunkhouse (32 wood / 14 stone, 4 beds, 1 heat, opens with the pass route). Beds 12 for 9 survivors.
- **Deep cold:** exposure x3 inside the research outpost's 9 m (about 33 s of warmth from full instead of 100).
- **Scripted players:** follow the objective's main chain first (the 14 pre-P3 plots), build area plots only from the Cold Surge step on, chop and mine ordinary nodes before ancient pines and deposits, and search salvage only when asked to explore (`--loot=1`). Without this the bots' deterministic "nearest node, every open plot, every interaction" behaviour treated the new areas as detours a goal-following player does not take.

## Processed wood, iron and the region's conclusion, P3B (2026-12-06)

- **Planks:** the Logging Outpost (restored sawmill) converts 2 stored wood into 1 plank, 3 planks a minute per working lumberjack at full productivity (`process_per_worker_minute_milli`), so a full crew makes up to 6 a minute from 12 wood. Processing only runs while a worker there is WORKING (heated, thawed, fed), never uses the fire's reserve, stops when storage has no room for planks, and its own flow category (`FlowTracker.PROCESSING`) keeps it out of heating and construction. Storage: planks 30.
- **Iron:** 6 deposits at the pass, 8 iron each in 4 pieces, durability 16, regrow 0.5/min; the worn pickaxe mines them (the reinforced pickaxe in P5 is 2.5x faster). Storage: iron 20.
- **Pass Waystation:** 16 planks, 10 iron, 20 stone, after the third west relay; 1 heat, 2 beds; completing it concludes Region 1.

## Progression freedom, P4 (2026-12-06)

- Removed `requires_surges` from the outposts and the fishing station; the geothermal station needs the storage expansion and the regulator (Research Station salvage).
- Scripted players explore (search salvage) once the tutorial chain is done, as a goal-following player does (open plots first, the regulator before other ruins); before that only with `--loot=1`.
- Result (efficient player, seed 7): storage expansion 560 s, surge 600-780 s, regulator and geothermal 890 s (spec window 600-900 s still met without the clock gate: preparing for the surge comes first). A player who ignores the warning recovers in 61 s.

## Region 1 pacing, P6 (2026-12-07)

- No costs raised. The sawmill's rate now matches the line above: 3 planks a minute per worker at normal productivity. Before the fix, `Processing` also multiplied the rate by the base worker productivity (0.16), so one worker made 0.5 a minute.
- Seed 7, 60 minutes, all seven scripted players: Region 1 is reclaimed at 36:44-46:38 scripted (efficient 42:17, about 59 minutes for a person at 1.4x), with all six upgrades and nine settlers, 0% of the time without an objective before the conclusion, and no forced waiting over 2 minutes. Details: docs/PROGRESSION_REPORT.md.

## Calibration log (spec 16.3)

### 2026-12-05, Phase 7A: headless runner vs physics bot

`tools/headless_run.gd` plays the real level with the game's own exposure and interaction code, but walks in straight lines at `player_move_speed x Simulation.movement_multiplier` (terrain and weather) with no collisions and no acceleration. Same scripted player as the physics bot (`tests/game/test_campsite_playthrough.gd`), weather seed 7.

| Milestone | Headless | Physics bot | Difference |
|---|---:|---:|---:|
| First resource | 3.9 s | 3.9 s | 0% |
| Campfire | 12.7 s | 12.8 s | -1% |
| Shelter | 105.9 s | 106.6 s | -1% |
| Storage expansion | 143.8 s | 145.3 s | -1% |
| Geothermal | 277.4 s | 273.2 s | +2% |

Within 2% through the first five buildings: obstacles and acceleration barely matter at this layout's distances. Later milestones diverge more because the two runners pick different plots once several are open (the bot follows plot order; the headless runner prepares for the surge). Recalibrate when the layout or player speed changes (Phase 7B tuning).

The flows behind the debug overlay and the runner's samples come from `sim/economy/flow_tracker.gd` (last-minute sums of production, construction, heating and documented losses per resource).

## Equipment, P5 (2026-12-06)

| Upgrade | Blueprint (salvage site) | Cost | Effect |
|---|---|---|---|
| Larger backpack | none | 12 wood, 8 food | backpack 24 -> 36 |
| Reinforced axe | Log Pile | 6 planks, 4 iron | damage 2.5 (starting 1.0) |
| Reinforced pickaxe | Pass Shelter | 4 planks, 6 iron | damage 2.5 |
| Insulated clothing | Hunter's Hut | 12 food, 2 planks | insulation 0.5 |
| Portable heater | Research Station | 6 iron, 8 stone | exposure x0.3 while it has backpack wood; 1 wood/min |
| Transport sled | Sled Wreck | 10 planks, 2 iron | +24 capacity; x0.9 speed while carrying more than 24 |

- Materials come from storage, never from the fire's reserve (`Equipment.spare`), and are consumed through the `workshop_materials` inventory (construction-like spending). The heater's wood counts as heating.
- No circular dependency: planks (sawmill, no upgrade) and iron (worn pickaxe) are reachable without any upgrade (`test_equipment.gd::test_no_upgrade_needs_what_only_it_makes_reachable`).
