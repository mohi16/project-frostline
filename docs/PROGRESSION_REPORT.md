# Progression report (P2, FB-20)

Question: why do players feel, within about 10 minutes, that nothing meaningful is left to do and no further resource areas are reachable? Answered with fresh-game headless runs of the real level and rules before any content was added. P3-P6 are planned against this.

## Method

`tools/headless_sim.tscn` (the Phase 7/9 headless economy simulation) now tracks, every 10 s, whether the player has a **meaningful achievable objective**: an open plot to build, a freed survivor who can be rescued (missing food counts, since food can be gathered; a missing bed counts only while a housing plot is open), or a revealed supply cache with loot. Gathering alone does not count: it matters only when it leads to one of these. When none exists, the stretch is a **bottleneck** with its cause and length. Meaningful progress events (a building finished, a survivor rescued, a cache emptied, a Cold Surge survived) and the gaps between them are recorded too, plus tree depletion near the camp. The report section is `summary.progression` in each run's JSON. The `--loot=1` option lets the scripted player empty revealed caches (off by default so the balance-check archetypes stay unchanged).

Runs: 60 game minutes each, weather seed 7, `--loot=1`, all seven scripted players. Scenarios asked for in the brief and the player that covers each:

| Brief scenario | Scripted player |
|---|---|
| Efficient player | `prepares` |
| Casual player | `casual` (walks at 0.7x) |
| Aggressive expansion | `over_recruits` (housing first, rescues as soon as possible) |
| Exhausts nearby nodes | every player gathers from the nearest nodes; tree depletion measured in all runs |
| Automation first | `automation_heavy` (takes from storage, lets workers gather) |
| Neglects heating | `ignores_heating` |
| Completes all construction early | `prepares` and `over_recruits` (build every plot as soon as it opens) |

Also run: `stockpiles`, `ignores_warning`.

## Results

| Player | All 14 plots built | Bottleneck: waiting for the first Cold Surge | Bottleneck: everything done | No objective (share of 60 min) | Longest gap without progress |
|---|---|---|---|---|---|
| prepares | 22:39 | 7:00-13:00 (360 s) | 22:40-60:00 | 2600 s (72%) | 2240 s |
| casual | 18:58 | 9:20-13:00 (220 s) | 19:00-60:00 | 2680 s (74%) | 2460 s |
| over_recruits | 16:55 | 7:00-13:00 (360 s) | 17:00-60:00 | 2940 s (82%) | 2580 s |
| automation_heavy | 16:30 | 7:00-13:00 (360 s) | 16:40-60:00 | 2960 s (82%) | 2600 s |
| ignores_heating | 17:55 | (no reserve fires built: gaps of 120 and 230 s) | 18:00-60:00 | 2520 s (70%) | 2520 s |
| stockpiles | 25:22 | 7:00-13:00 (360 s) | 25:30-60:00 | 2430 s (68%) | 2070 s |
| ignores_warning | 18:07 | (gaps of 140, 240, 160 s) | 18:10-60:00 | 2510 s (70%) | 2510 s |

No softlocks: 0 deaths, 0 invariant violations, every player built all 14 plots and rescued all 3 survivors. Humans are about 1.3-1.5x slower than the scripted players (spec 14), so the pre-surge content ends around minute 9-10 for a person, which is exactly what the playtesters reported.

Further gaps without a bottleneck (something was achievable, but it took long): `prepares` 850-1210 s and `stockpiles` 870-1390 s before the fishing station, because a workplace is only worth building with a free settler and the level has three survivors (the lumber camp takes one); `casual` 960-1080 s.

## What each suspect showed

| Suspect | Finding |
|---|---|
| Node depletion | Not a cause. At least 53 of 63 trees stand at all times; the nearest standing tree is never farther than 18 m from the depot. |
| Regeneration | Trees regrow 2 wood/min, rocks 1 stone/min, bushes 1 food/min, holes 6 food/min, and stumps return; nothing runs out for good. |
| Accessible quantities | 60 trees, 25 rocks, 15 bushes, 2 fishing holes, all reachable. More than the construction needs. |
| Distribution | Every plot, survivor and cache lies in about 35 x 27 m (x -12..22, z -10..17) of a 90 x 90 m map. The rest is the same scattered trees, rocks and bushes: nothing to find, so no reason to go there. **Missing content.** |
| Construction dependencies | A short chain (campfire, shelter, then relays, storage, reserve fires, lumber camp). By 7:00 (scripted) everything not surge-locked is built. |
| Plot unlock requirements | Four of 14 plots (geothermal station, both outposts, fishing station) open only after the first Cold Surge, which ends at 13:00. **Timed gate: 4-6 min of forced waiting for every player who builds efficiently.** |
| Cold Surge gates | The surge itself is a good event, but the plots behind it turn it into a waiting room. During the warning the objective ("store 20 wood") is met in a minute. |
| Heating coverage | Coverage grows only with relays; the three relays are the only expansion and all open by minute 4. |
| Recruitment | Three survivors in total, all reached by about minute 6 (scripted). After that, no new settlers exist, so new workplaces have no one to work them. |
| Worker automation | Works (utilisation 85-97%). It frees the player, but the freed time has nothing to go to. |
| Map boundaries | Walls at +-45 m; nothing important near them. |
| Unreachable resources | None. |
| Backpack and storage limits | Storage fills (wood 60) in long runs but never blocks a goal; backpack 24 is fine for these costs. |
| Objective recommendations | After the fishing station the objective reads "Settlement established - look beyond the frost line", but nothing waits beyond it. During the surge wait the objective is already met. **Unclear guidance at both points.** |

## Diagnosis

A combination, in this order of weight:

1. **Insufficient content (main cause).** 14 plots, 3 survivors and 4 caches, all within a few minutes' walk of the camp, are finished by minute 17-25 (scripted), about 25-35 minutes for a person. After that there is nothing at all: 68-82% of a 60-minute session has no meaningful objective.
2. **Progression gating.** The first-surge lock on four plots creates a 4-6 minute wait for anyone who plays well; the playtesters' "10 minutes" is this wait. The population cap (3) gates workplaces.
3. **Unclear guidance.** The objective has nothing to point at while waiting and after completion, and points "beyond the frost line" where there is nothing.
4. **Not** resource exhaustion, map reachability or a technical softlock.

## What P3-P6 must do (plan)

- **P4 (gates):** replace the time gate. The outposts and the fishing station open from the territory (relays reaching them), not from the surge; the geothermal station needs something found in the world (a part from the research outpost) instead of waiting for the surge. Several goals run at once after the tutorial, and the objective always offers the nearest open one.
- **P3 (content):** connected areas across the whole map, each with a purpose: northern forest (large old trees, a survivor), frozen lake (fishing, a survivor on the ice), abandoned logging outpost (restorable sawmill, supplies), mountain research outpost (geothermal part, blueprints, a cold zone), mountain pass (stone field, a survivor group, the route out). Landmarks visible from a distance; more survivors (so new workplaces have workers) and caches spread out; routes that need heat or equipment.
- **P5 (equipment):** a workshop and six upgrades whose effects open those areas (warmer clothing and portable heat for the cold zones, a sled and larger backpack for the far areas, better tools for the large trees and stone field).
- **P6:** re-run this report after P3-P5; target: no bottleneck longer than about 2 minutes before the 45-60 minute mark, and the warning in every headless report.

Raw data: `.godot/sim_reports/p2/<player>.json` (`summary.progression`) and `.csv` (per-sample `options`).

## P6 re-run after P3-P5 (2026-12-07)

Same method: 60 game minutes, seed 7, all seven scripted players, on the expanded Region 1 (P3), without time gates and with goals (P4), with the workshop and equipment (P5). No costs were raised. The report now records `region_complete_s` (the Pass Waystation, which concludes Region 1) and adds a `warnings` entry, "forced waiting", for every stretch over 2 minutes without a meaningful objective that starts before the conclusion.

| Player | Region reclaimed | Upgrades (first-last) | Ruins/caches emptied | Population | Longest gap without progress before the conclusion | Forced waiting > 2 min | No objective before the conclusion | Worker utilisation | Progress after the conclusion |
|---|---|---|---|---|---|---|---|---|---|
| prepares (efficient) | 42:17 | 6 (19:50-39:50) | 9 | 9 | 200 s | none | 0% | 89% | last survivor |
| casual (slower, 0.7x walk) | 46:38 | 6 (33:10-45:00) | 9 | 9 | 320 s | none | 0% | 92% | last survivor |
| over_recruits | 43:41 | 6 (24:40-41:00) | 9 | 9 | 240 s | none | 0% | 70% | - |
| automation_heavy | 40:18 | 6 (20:20-39:40) | 9 | 9 | 580 s (includes the 30:00 Cold Surge) | none | 0% | 85% | last survivor |
| ignores_heating | 36:44 | 6 (20:20-37:00) | 9 | 9 | 380 s | none | 0% | 84% | portable heater |
| stockpiles | 37:10 | 6 (19:20-34:00) | 9 | 9 | 230 s | none | 0% | 90% | last survivor |
| ignores_warning | 39:28 | 6 (17:30-38:30) | 9 | 9 | 310 s | none | 0% | 89% | three survivors |

0 deaths and 0 invariant violations in every run. Times are scripted; people are about 1.3-1.5x slower (spec 14), so the efficient path is about 55-63 minutes for a person (1.4x: 59 min), inside the 45-60 minute target at its upper end. The slower player at 1.4x is about 65 minutes: a first-time player can run past the hour, which is acceptable for a first region but worth watching in the playtest.

- **Time between milestones:** 45-48 progress events (plots, rescues, ruins, upgrades, surges) before the conclusion; median spacing 30-40 s, mean 48-60 s.
- **Forced waiting:** none. Every stretch over 2 minutes before the conclusion had an achievable goal (in practice: a Cold Surge being sheltered from, food for a grown settlement, iron mined with the worn pickaxe, planks from the sawmill). The P2 waits (4-6 minutes for the first surge, then nothing after minute 17-25) are gone.
- **Time without objectives:** 0% before the conclusion in every run (P2: 68-82% of the hour).
- **Exploration:** the 9 ruins and caches are emptied between 4:10-5:20 and 22:10-34:50, one every 2-3 minutes in the middle third of the region; the regulator at the research station comes first (geothermal station 14:50-18:05).
- **Equipment:** the larger backpack follows the workshop (17:30-33:10); the five blueprint upgrades follow as planks and iron come in, the last at 34:00-45:00, all before the conclusion.
- **Worker utilisation:** 84-92% (70% for over_recruits, whose crowded settlement goes hungry 36% of the time). Automation saves about 2 minutes on the region (automation_heavy 40:18 against prepares 42:17).
- **Voluntary continuation:** after the waystation, 1-3 survivors and the odd upgrade remain, then the report's only bottleneck: "everything built, nothing left to find", with the in-game message that Region 1 is reclaimed and this is all the current content.
- **Repetition:** wood stays the main hand resource until the sawmill and workers take over; storage for planks is full 26-34% of the time late in the region (a surplus, not a wait).

**Fixed on the way (P6):**
- The sawmill made 0.5 planks a minute per worker instead of 3. Its rate was multiplied by the base worker productivity (0.16) as well as the modifiers. Planks alone kept the waystation waiting about 16 minutes. The rate is now relative to a normal worker.
- Scripted-player stalls:
  - It did not explore at the last tutorial step.
  - It carried a plot's materials to storage, which keeps them in the pack.
  - It counted less than one unit of room as room.
  - It walked to ruins whose contents had nowhere to go.
  - It kept a pack full of food when storage was full; it now drops it, as a person would from the backpack panel.
  - It foraged instead of delivering a load that finishes a plot.

None of these were player-facing.

**Human playtest (efficient vs inexperienced):** play a fresh game twice, once following the recommended goal and once wandering. In each run, write down:
- the time of the geothermal station, the workshop, the first upgrade, the sawmill and the waystation
- any minute where you did not know what to do or were waiting

The scripted reference is in the table above.

Raw data: `.godot/sim_reports/p6/<player>.json`, `.csv`, `.log`.
