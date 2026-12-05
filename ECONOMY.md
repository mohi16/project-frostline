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

## Construction (Phase 3)

| Building | Cost | Effect now | Opens when |
|---|---|---|---|
| Campfire | 8 wood | Heat source (Phase 5A) | New game |
| Basic shelter | 12 wood, 4 stone | Warm respawn point (Phase 4), needs 1 heat (5A); housing in Phase 8 | Campfire complete |
| Storage expansion | 15 wood, 5 stone | Storage +40 wood, +20 stone, +20 food | Shelter complete |

- Each active site is a **reserved** ledger inventory capped at its cost. `transfer` cannot take from it; only `release` (cancel refund) and `consume` (completion) can. Over-delivery is rejected and stays with the player.
- Completion consumes the delivered materials (`total_consumed`). Conservation now reads `stored + reserved + carried = start + produced - consumed`.
- **Cancel** (hold C / gamepad B for 1 s at a site): refunds everything delivered, storage first, overflow to the backpack. All or nothing: if storage plus backpack cannot hold the whole refund, nothing moves and the site says "No room to refund". The site stays open with nothing delivered. No cancellation cost.
- **Storage step** (at the depot): deposit what active sites do not need, then pick up from storage what they still need. The backpack therefore keeps construction materials when passing storage.
- **No-softlock rule:** the player never gathers more of a resource than active sites still need plus free storage for it. Every carried unit can always be delivered or deposited. The HUD says "<resource> storage is full" when this stops gathering.
- Softlock check for the first shelter: shelter needs 16 units with a 12-unit backpack, so partial deliveries are required and supported. Sites accept materials directly, so storage capacity never blocks building. Nodes regrow and manual gathering is always available.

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
- Two reserve campfires (8 wood each) open after storage expansion. North and south outpost shelters (12 wood + 4 stone each) open after their relay. The fully expanded map needs **4.5 heat normally / 9 during the surge**. Campfire + geothermal provide 8 capacity; both reserve fires raise it to 12. Geothermal remains free and supplies output first.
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
