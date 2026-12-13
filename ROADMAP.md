# Roadmap

Phases from spec section 18. Each phase stops for approval before the next. Listed in build order (revised 2026-12-06: Immersion update, then the Progression update P1-P6 ahead of 13B-13G; see the spec and DEVELOPMENT_LOG.md); the numbers are names.

| Phase | Name | Status |
|---|---|---|
| 1 | Technical foundation | Done |
| 1B | CI | Done |
| 2 | Resource gathering and core feel | Done (manual playtest pending) |
| 3 | Construction and first steps | Done (manual playtest pending) |
| 4 | Personal survival | Done (manual playtest pending) |
| 5A | Heat network and calculations | Done (playtested, merged) |
| 5B | Frost line visuals and thaw rewards | Done (playtested, mood pass, merged) |
| 6A | Deterministic weather simulation | Done; CI 149/149, merged with approval |
| 6B | Cold Surge gameplay | Done; CI 164/164, merged with approval (manual QA pending) |
| 6C | Weather presentation and game feel | Done; CI 171/171 + clean launch, 1280x800 rendered QA, merged with approval (manual playtest pending) |
| 7A | Headless simulation, debug overlay, invariant sweep | Done; CI 183/183, merged with approval |
| 7B | Balance checks and Region 1 tuning (start to end of first surge) | Checks done and merged; Region 1 tuning continues (see 7D) |
| 7C | Android smoke test, performance/renderer review, playtest script, gate | Merged: playtest script done, sim tick measured; Android blocked (no export templates); rendering measurement and gate pending |
| G | Gathering redesign (tool chopping/mining, ground drops) | Done; playtested and approved, merged |
| 7D | Region 1 tuning toward spec 14 pacing, rendering measurement, then the gate | Tuning done; CI 210/210, merged with approval. Rendering measurement and gate pending |
| 8A | Survivors, population, housing, food consumption | Done; CI 222/222, merged with approval |
| 8B | Workers: professions, lumber camp, scheduling, navigation, physical transport | Done; CI 233/233, merged with approval |
| 8C | Fishing station, workers and cold/Cold Surges, productivity modifiers | Done; merged at the user's instruction (auto-approve) |
| 8D | Readability pass: resource icons, worker statuses, objectives, building requirements, production/demand feedback (dev quick save/load moved to Phase 10) | Done; merged at the user's instruction (auto-approve) |
| 7 gate | Playtest gate with 5+ outside players (docs/PLAYTEST.md), deferred to here | Passed (2026-12-06, run and reported by the user) |
| 9A | Economy simulation step 2: archetypes, step 2 measurements and warnings, survivor/worker pacing checks, fisher check | Done; merged at the user's instruction (auto-approve) |
| 9B | Automation-heavy / over-recruit archetypes, 50-worker stress test (upgrade payback waits for upgrades) | Done; merged at the user's instruction (auto-approve) |
| 10 | Persistence and reliability (includes the dev quick save/load moved from 8D) | Done; CI 304/304 + save smoke OK, merged with approval |
| 13 | Immersion update (visual polish and game feel), moved before 12 by the user | 13A done; 13B-13G after P6 |
| 13A | Art direction, asset strategy, showcase scene, CI rendering spike | Done; CI 304/304, approved, merged (spike merged too) |
| P1 | Input prompt simplification: one binding per action for the active device, keycap/button icons, with the minimalist HUD (takes 13E's HUD target) | Done; CI 314/314, approved, merged |
| P2 | Investigate early progression dead ends: fresh-game scenarios, every bottleneck with cause and length (FB-20) | Done (docs/PROGRESSION_REPORT.md); merged at the user's instruction (autonomous P1-P6) |
| P3 | Region 1 expansion: connected areas with distinct purposes and landmarks (takes Phase 12's Region 1 territory and most of R1); design in docs/REGION1_DESIGN.md | Done; merged at the user's instruction (autonomous P1-P6) |
| P3A | World layout, area definitions, landmarks, salvage sites, deep cold, find-gated heat routes, progression dependency design | Done |
| P3B | Sawmill and planks (processed wood), iron deposits, Pass Waystation and the Region 1 conclusion | Done |
| P4 | Continuous progression: concurrent goals, review the Cold Surge and geothermal gates | Done; merged at the user's instruction (autonomous P1-P6) |
| P5 | Workshop and first equipment line (takes Phase 12's equipment) | Done; merged at the user's request for a playtest, CI green after |
| P6 | Progression balance and playtest: 45-60 minute Region 1 target, bottleneck warning in the headless reports | Done (docs/PROGRESSION_REPORT.md, P6 section); merged at the user's instruction (autonomous P1-P6); human playtest pending |
| 13B | Terrain: snow relief (flat collision), hills beyond the walls, area decoration and drifts, thawed grass along the frost line, frost-line edge fix | Done (brief confirmed 2026-12-08); CI green, approved by the user, merged |
| 13C-13G | Buildings, lighting/weather, game UI (rest of 13E), audio/feel, performance and playtest, on the expanded Region 1 | Each brief confirmed by the user first. 13F: an early audio slice (CC0 effects, footsteps, music) merged at the user's request on 2026-12-13; listening pass pending |
| 12 | Exploration and equipment: what P3 and P5 do not take (territory beyond Region 1, advanced tools and vehicles, further tech) | Not started |
| 11 | Wildlife and defense | Not started (only if it improves the core loop) |
| QOL-A | QOL Update 1: bug investigation (deposit sound, supply cache, settler movement); feedback register | Done; CI 254/254, merged with approval |
| QOL-B | Intentional interactions (E / Tab / H), no automatic spending | Done; CI 261/261, merged with approval |
| QOL-C | Inventory and storage interface, backpack 24 (provisional), shelter 30/10 | Done; merged with approval |
| QOL-D | Compact HUD, contextual world labels, heating overlay, responsive layout | Done; CI 284/284 (with E, F), merged with approval |
| QOL-E | Building identity, worker overview and assignment | Done; CI 284/284 (with D, F), merged with approval |
| QOL-F | Actionable objectives, contextual tutorials | Done; CI 284/284, merged with approval |
| QOL-H | Storage panel redesign: Frostline UI theme, click-to-transfer inventories | Done; CI 287/287, merged with approval |
| Char A | Shared low-poly survivor figure (KayKit, CC0) for player, workers, survivors | Done; CI green, merged with approval |
| Char B+C | Animation; carried loads, stowed tools, breath | Done; CI 298/298, frames reviewed, merged with approval |
| QOL-G | New independent playtest and acceptance (current build, in parallel with 13A) | Playtests running (user); first findings FB-19 (input prompts) and FB-20 (nothing to do after ~10 min) |
| R1 | Region 1 completion: final polish pass (content moved into P3-P6) | Not started |
| Demo | External demo testing (longer-term engagement) | Not started |
| 15 | Content expansion | Not started |
| 14 | Mobile adaptation (conditional) | Not started |
