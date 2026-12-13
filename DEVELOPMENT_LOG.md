# Development log

## 2026-12-04 — Phase 1: technical foundation

**Environment:** Windows 11 Pro, Godot 4.7.2 stable (`4.7.2.stable.official.ed1daf0bf`, at `D:\Tools\Godot\4.7.2\`), GUT 9.7.1, Git 2.56.1.windows.1, git-lfs 3.8.1.

**Built**
- `project.godot`: Mobile renderer, `untyped_declaration` = error, 1280×800 base viewport, physics interpolation on, `Sim` autoload, input actions `move_left/right/forward/back` (WASD, arrows, left stick).
- `data/balance/`: `Balance` resource + `default_balance.tres` (tick rate, player speed/accel).
- `sim/core/simulation.gd`: empty deterministic tick with `to_save_data`/`load_save_data`.
- `game/core/sim.gd`: the only autoload; fixed-tick accumulator, max 10 ticks per frame.
- `game/input/movement_input.gd`: input abstraction returning one movement vector.
- `game/player/`: capsule `CharacterBody3D`, camera-relative movement, acceleration, faces direction.
- `presentation/camera/follow_camera.gd`: orthographic, angled 45° yaw / 35° pitch, exponential follow.
- `game/world/`: snowy ground, sun with shadows, fog, seeded scatter of 60 trees and 25 rocks, boundary walls.
- Tests: sim tick/save, architecture check, input (keyboard + gamepad events), movement, collision, camera follow.
- `tools/compile_check.gd`: loads every project script/scene, fails on parse errors.

**Decisions**
- Camera lives in `presentation/camera/` (not in the spec's folder list): it only reads the player's position.
- Architecture check is a GUT test, so it runs wherever tests run (local and CI). Shortcut: text-pattern scan, catches direct use only.
- `Sim` exposes the loaded `Balance` so game nodes read balance from one place.
- Physics interpolation is on so the 60 Hz physics player looks smooth on high-refresh monitors; the camera turns interpolation off for itself and follows the interpolated transform.
- Spec kept in the repo as `PROJECT_FROSTLINE_SPEC.md`; other docs summarize it instead of duplicating it.
- GitHub repo `mohi16/project-frostline`, **public** so free secret scanning and push protection work (not available on free private repos). Dependabot alerts on. Commits use the GitHub noreply email so no personal address is published.

## 2026-12-04 — Phase 1B: CI

- `.github/workflows/ci.yml`: Ubuntu, Godot 4.7.2 Linux binary verified against the pinned SHA512 from the official `SHA512-SUMS.txt`, cached; import, compile check, GUT tests. Actions pinned to commit SHAs, `permissions: contents: read`, no secrets used.
- **LFS in CI:** checkout uses `lfs: true`. The only LFS files are GUT's fonts/icons; pointer files would break the headless import.

## 2026-12-04 — Phase 2: resource gathering and core feel

**Built**
- `sim/economy/resource_ledger.gd`: central ledger, integer milli-units, explicit accepted/rejected results (`TransactionResult`), signals `changed` / `produced` / `transferred`, save data.
- `sim/economy/resource_nodes.gd`: trees, rocks and forage bushes as sim data; gathering, exact integer regrowth, sorted-id tick order, save data.
- `data/gather_nodes/*.tres`: node definitions. `Balance` gained backpack, storage, reach and deposit values.
- Game: `GatherNode` (tree/rock/bush scenes; visual shrinks as it empties), storage depot at the campsite, `GatheringComponent` on the player (automatic proximity gathering in swings, interrupted by leaving reach, automatic one-unit-at-a-time deposit).
- World: guaranteed trees/rocks/bushes near the campsite plus 15 scattered bushes; ids from spawn order.
- Presentation: backpack block stack (drop-in pop with squash, blocks fly in an arc to storage), HUD (storage, backpack bar, pulsing "Backpack full" / "Storage full" messages), procedural placeholder sounds, swing animation, node shake, camera punch and gamepad rumble on deposit.
- `Sim.reset()` starts a fresh simulation (used by tests; later by "new game").

**Decisions**
- Node definitions in `data/gather_nodes/` (not in the spec's folder list): they are neither resources nor buildings.
- Node contents are not stock; gathering is production. Regrowth is capped at node capacity (a node limit, not a ledger clamp).
- Gather cooldown runs on physics frames in the game layer; the sim only receives the completed-cycle command. The headless sim (Phase 7) models gathering time directly.
- Sounds are generated in code, so there are no audio files or licences yet.
- Camera view size 22 → 16 m so props and the backpack stack read clearly.
- `node_changed` fires only on whole-unit changes, so 100 nodes regrowing cost almost nothing.

**Verification**
- 37/37 tests pass headless, including conservation over 2000 random commands, partial accept/reject, regrowth exactness, JSON round trips, and scene-level gather/interrupt/full-backpack/deposit/full-storage tests.
- A real windowed frame (Mobile renderer, 1280×800) was rendered and checked: HUD readable, stack visible, warning shown.
- Not verified by hand: how it feels to play, sound mix, gamepad rumble on real hardware.

## 2026-12-04 — Phase 3: construction and first steps

**Pre-phase regression check:** 37/37 tests passed on `3d57aea`. Review found three things Phase 3 had to change: depositing dumped construction materials; blocks always flew to the depot; tests ran against real time.

**Built**
- Sim: `ResourceLedger` gained reserved inventories (`release`, `consume`, `remove_inventory`, `add_capacity`, `plan_split`, `total_consumed`); signals now fire after all state of a command changed. `ConstructionLedger` (sites, deliver, complete, cancel, outstanding need, save data). `Tutorial` objectives derived from state. `ResourceNodes.gather` takes an optional limit.
- Data: `BuildingDef` + campfire, basic shelter, storage expansion. Balance: `site_range`, `deliver_seconds_per_unit`.
- Game: `ConstructionSite` plots with staged buildings (3-4 stages; last only on completion), plot ring, billboard label with remaining materials and hints. `InteractionComponent` replaces `GatheringComponent` (renamed with history) and adds priorities, delivery, storage step, hold-to-cancel and the no-softlock gather limit. Input action `cancel_build` (C / gamepad B).
- Presentation: blocks fly between backpack and the actual storage or site; delivery thunks with rising pitch, swing, camera punch, rumble; completion chime, big punch, strong rumble, particle burst; open and cancel sounds; HUD goal line and "storage full" blocker message.
- Tests: `--fixed-fps 60` locally and in CI. New sim tests (reservations, consume, plan split, construction edge cases, random-command conservation, save round trip) and scene tests (delivery, stages, label, interruption, hold-cancel, blocked cancel, priorities, unlock order, no-softlock gather, storage step) plus a bot playthrough and round-trip measurement.

**Bugs found and fixed during the phase (each has a test)**
- A blocked cancel's "No room to refund" hint was overwritten in the same frame.
- A plot opened when its required site *started* instead of when it *completed* (found by rendering a frame).
- Softlock: a full backpack of a resource with full storage and no construction need could block all progress. Fixed by the no-softlock gather rule.
- Bot timing: one awaited GUT physics frame can span two engine frames; the bot clock now reads `Engine.get_physics_frames()`.

**Decisions:** see GAME_DESIGN.md decisions log and ECONOMY.md construction section. Buildings have no collision yet (the player can stand inside a plot); revisit when the shelter gets an interior in Phase 4.

**Verification**
- 76/76 tests pass headless with fixed fps; deterministic results across runs.
- Measured pacing and round trips are in ECONOMY.md: first resource and first construction meet targets; shelter and wood round trips are faster than spec (deferred to Phase 7 tuning).
- Rendered frames checked: only the next plot is open, label readable at 1280x800, stages match delivered share, completed campfire glows.
- Needs manual verification: feel of delivery/completion feedback, sound mix, hold-to-cancel discoverability, gamepad B and rumble on real hardware, human pacing.

## 2026-12-04 — Phase 4: personal survival

**Pre-phase regression check:** 76/76 tests passed on `532c372`, clean tree.

**Built**
- Sim: `PlayerSurvival` (health, warmth, zones, insulation with lower bound, death resolution, dropped pack with 25% documented loss, one-pack rule, pickup, respawn point, save data). `ResourceLedger.lose()` and `total_lost`. Survival ticks inside `Simulation.tick`.
- Data: `ClothingDef` (starting clothes, winter coat, insulated coat), `HeatSourceDef` (campsite stove, campfire), `BuildingDef.heat_source` / `shelter_radius`, survival values in `Balance`.
- Game: `HeatSource` (active always, or once its building is complete; draws its zones on the ground), campsite stove (permanent warm spot by the spawn), `RespawnPoint` (campsite; inside the shelter), `ExposureSensor` (zone + position to the sim, sets respawn on using a warm shelter), player respawn on `died`, dropped-pack pickup as interaction priority 3.
- Presentation: warmth and health bars, zone line with seconds of warmth left, cold and freezing warnings, frost vignette shader, death fade and message, dropped-pack beacon with contents and distance line; cold chime, heartbeat with rumble at zero warmth, death sound.
- Tests: survival sim (Phase 4 balance check: 100 s to zero warmth; recovery rates; coats and bound; health drain and death timing; pack drop, replacement, empty-handed death, pickup; conservation with losses; save round trip) and scene tests (start warm, exposure, campfire heats only once built, warm shelter and respawn, death drop and campsite respawn, pickup, death while delivering, start area recoverable). The bot now warms up like a careful player and must never die.

**Decisions:** see GAME_DESIGN.md decisions log and ECONOMY.md survival section.

**Verification**
- 100/100 tests pass headless with fixed fps; 0 warnings in the test output.
- Rendered frame checked: warning, seconds left, bars, frost vignette at the edges, death message, pack beacon, label and distance line.
- Finding: in fixed normal weather on the placeholder map, warmth never forces the bot back to a fire; trips cost about 20-36% warmth. Recorded in ECONOMY.md; weather (Phase 6) and deep snow (5B) supply the pressure.
- Needs manual verification: whether the cold warnings and vignette feel right, death pacing and message clarity, whether players find their pack, heartbeat/rumble on real hardware.

## 2026-12-04 — Phase 5A: heat network and calculations

**Pre-phase regression check:** 100/100 tests passed on `bd203cb`, clean tree.

**Built**
- Sim: `HeatNetwork` (lit sources, relay zones with breadth-first connection, consumer assignment, priority/depth zone allocation with parent chains, demand-following output with free heat first, integer fuel burn with remainder, fuel minutes left, change signal, save data). Ticks between resource nodes and survival.
- Data: `HeatSourceDef` gains capacity and fuel; geothermal station and heat relay buildings; shelter heat demand and priority; relay upkeep and fuel reserve in `Balance`.
- Game: plots register with the network; hot spring; geothermal and three relay plots; campfire flame/light only while lit; exposure reads the frost line; storage step keeps the fuel reserve; tutorial step for geothermal.
- Presentation: heat panel (used/capacity/demand, wood per minute, minutes of fuel, campfire out, shortage, unheated buildings) and a debug frost-line outline (warm = heated zone, red = cut).

**Verification**
- Heat sim tests (18 + 1) ran and passed locally before local runs were paused.
- At the user's request (local Godot windows interrupt their game), the remaining checks run in CI only: compile check, all scene tests (heat, updated survival), and the bot playthrough through geothermal and relays. See the CI run on branch `phase-5a`.
- CI on `phase-5a` (`be421b5`): 124/124 tests passed, including the bot playthrough through geothermal and all relays.
- User playtested the branch and asked to merge; fast-forwarded into `main` and the branch was deleted.

## 2026-12-04 — Phase 5B: frost line visuals and thaw rewards

**Pre-phase regression check:** CI on `main` (`c2b7e57`) green; local Godot runs still paused at the user's request.

**Built**
- Sim: thaw levels per zone in `HeatNetwork` (rise over `thaw_seconds`, fall over `refreeze_seconds`, outlive their zone while refreezing, saved); `is_point_thawed`, `is_building_operating`, `get_thawed_circles`, `get_refreezing_zones`. `ThawDiscoveries` (caches and road segments, permanent reveal on first thaw, collect as production, saved). `Simulation.movement_multiplier`.
- Data: `BuriedCacheDef` (small and large supply cache); frost-line values in `Balance`.
- Game: player speed by ground; exposure and shelter warmth from thawed ground; paused-building label; buried caches (snow mound hint, crate and contents once revealed, collected as interaction priority 3 after the dropped pack); old road strips.
- Presentation: thaw ground shader (snow, slush band, ragged melting edge, frost glints, earth and grass inside) fed with thawed circles every frame; red rings on refreezing zones (replaces the 5A debug outline); reveal toast, sound and burst; heat panel lines for refreezing ground and frozen buildings.
- Tests: frost line sim (gradual thaw from the centre, gradual and reversible refreeze, ~20 s full refreeze, cut zones never thaw, pause and resume, speed by ground, reveal once and stays, collect is production and conserves, save round trip) and scene tests (same walk on snow / thawed / road, cache revealed and collected, refrozen shelter shows FROZEN). 5A/4 scene tests now wait for the thaw.

**Verification:** CI only (see the run on branch `phase-5b`). The ground shader cannot be checked headless (CI uses the dummy renderer, which does not compile shaders): it needs one rendered frame before merging.

### Phase 5B mood pass (user request, from two reference images)

- Cold dusk lighting (dark blue background, cooler and lower ambient, moonlight, denser fog, glow for fire), a subtle dark screen-edge vignette.
- Faceted low-poly pines with stacked tiers and snow on each tier, one shared mesh with vertex colours (one draw call per crown, same as before).
- Falling snow around the player (world-space particles), a taller visible campfire flame with warmer, larger light, a hot spring with a mineral terrace ring and finer steam, gravel-coloured old road.
- Checked with rendered frames (Mobile renderer, 1280x800): the thaw ground shader works on first render; frost line, fire and HUD stay readable. 136/136 tests pass locally.
- User playtested the mood pass and asked to merge; `phase-5b` fast-forwarded into `main`.

## 2026-12-05 — Phase 6A: deterministic weather simulation

The user split Phase 6 into 6A (weather simulation), 6B (Cold Surge gameplay) and 6C (presentation), each stopping for approval. An earlier all-in-one Phase 6 draft was parked unmerged on the local branch `phase-6-draft`; 6A was rebuilt from `main`.

**Pre-phase checks:** regression suite re-run in CI on `main` (`275d7ea`). Documentation reviewed; stale statements fixed (ECONOMY construction effects, fixed weather multiplier, fuel-less heat sources, Phase 3-only pacing note; superseded Phase 4 decisions marked; AGENTS workflow now records CI-first testing and asking before local Godot windows; roadmap split into 6A/6B/6C).

**Built**
- Data: `WeatherDef` (exposure and demand multipliers, weight, earliest time, duration bounds, allowed next states); clear, snowfall, heavy snow, blizzard, Cold Surge (weight 0). `Balance.weather_states`, `starting_weather`, `weather_seed`; the fixed `Balance.weather_multiplier` is removed.
- Sim: `Weather` (fixed-tick, seeded, whole-tick durations, transition rules, `weather_changed` signal, read-only `state` / multipliers / `state_seconds_left` / `elapsed_seconds`, save data with seed and RNG state as strings). `Simulation._apply_weather()` is the single path into `PlayerSurvival.weather_multiplier` and `HeatNetwork.demand_multiplier`, applied every tick and after loading.

**Investigation: overlapping zones.** No double counting: a building belongs to exactly one zone, each relay pays full upkeep regardless of overlap, each source contributes exactly its capacity (tests added). One open question for 6B: a lit campfire with nothing to heat holds its 8 m zone for free.

**Tests added:** same seed same sequence over 4 game hours; different seed differs; every state lasts exactly its rolled duration and within bounds; transitions follow the rules and earliest times; the Cold Surge never appears at random; first 5 minutes only clear/snowfall; save/load continues identically for an hour; heat demand and warmth loss per state applied once (coat x weather counted once); blizzard empties warmth in 40 s (spec 9); recovery by a fire unaffected by weather; overlapping zones count demand once; overlapping relay pays full upkeep.

**Verification:** [CI run 47420530792](https://github.com/mohi16/project-frostline/actions/runs/47420530792) on `phase-6a` (`5f7ceb1`) passed project import, compile check, and **149/149 tests** across 16 scripts, including all 11 weather tests, the architecture check, and the campsite bot playthrough. The runner used Godot `4.7.2.stable.official.ed1daf0bf`. No `WARNING:` entries; the two duplicate-registration errors were explicitly expected by their tests. No local Godot process was launched for this verification.

**Handoff:** Phase 6A is verified and awaits approval to merge. Phase 6B remains unstarted: scheduled Cold Surge warning/countdown, demand and exposure effects, chilled state, recovery, and a way to build the extra heating capacity required for preparation. The free-territory campfire question above remains a 6B design decision. Weather visuals and audio remain in 6C.

## 2026-12-04 — Phase 6B: Cold Surge gameplay

User approved merging 6A and starting 6B. Fast-forwarded `main` to `b7546b5` and pushed; implementation is isolated on `codex/phase-6b`. The 6A handoff above is superseded by this approval. Pre-phase baseline: CI on `b7546b5` passed 149/149 tests, import and compile check. No local Godot process was launched.

**Acceptance:** fixed-tick warning at 7:00 and three-minute surge at 10:00; weather applied once; preparation can hold the frost line; shortages refreeze gradually; affected buildings recover without destruction; chilled state and all event clocks survive JSON save/load. Verify by pushing and reading CI. Human preparation pacing and presentation QA remain pending.

**Built**
- `ColdSurge`: saved schedule, warning/start/end signals, exact countdowns, affected-building IDs, completed-event count, two-minute chilled recovery and a future-worker productivity hook.
- Weather temporarily uses the Cold Surge definition through the existing single `Simulation._apply_weather()` path. Regular weather timer/RNG are suspended and saved, then resumed after the event.
- Two reserve campfire plots and two optional outpost shelter plots; storage protects 30 wood through warning/event. The HUD shows warning/countdown, preparation instructions, active countdown, and affected-building/recovery guidance.
- Sim and scene tests for event boundaries, recurrence, non-default tick rate, weather restoration, preparation, shortages, fuel exhaustion/refuelling, gradual recovery, conservation, phase-specific JSON round trips, plot unlocks, HUD text, emergency stove safety and storage reserve. The movement bot now builds all 11 plots and accounts for their construction/fuel separately.

**Decisions:** see GAME_DESIGN.md and ECONOMY.md. Keep demand-based fuel with no idle burn; use fixed plots instead of adding free placement. Recurrence is temporarily every 20 minutes until progression exists. Chilled is settlement state for future workers, not a player penalty. No survivors, repair system, weather VFX/audio or visibility changes are introduced in this subphase.

**Bugs caught during verification:** the first CI run passed 161/162 tests; a JSON round trip during an active surge exposed float tick counters in the suspended regular-weather record. Its loader now restores explicit integer counters, as it does for the active weather. The regression test compares complete simulation state through warning, active surge and chilled recovery. Recovery also records lost empty zones, so it cannot claim the frost line held merely because no building froze.

**Verification:** [CI run 47428633436](https://github.com/mohi16/project-frostline/actions/runs/47428633436) on `33d6804` passed import, compile check and **164/164 tests** across 18 scripts, with no `WARNING:` entries. This includes all 15 new surge/preparation tests, the architecture check and existing regressions. The movement bot completed all 11 plots in **821.0 s with zero deaths**. Starting from an expanded camp with no fuel, its warning-only preparation test used real movement/gathering/delivery to store **30 wood and build both reserve campfires in 98.0 s**, with zero deaths. Prepared scenes keep every building running; unprepared outposts refreeze and resume after the surge; fuel exhaustion is reversible; JSON snapshots continue identically through all event stages. The empty-zone test fixture initially exceeded backpack capacity; its helper now makes normal partial deliveries. No local Godot process was launched.

**Manual checks pending:** play from warning through recovery; stockpile fuel and build reserves; compare an expanded camp without reserves; confirm labels/countdowns fit at 1280x800. Do not start a local playtest or render without asking first. Human pacing and weather presentation remain unverified. Phase 6B awaits approval to merge; 6C is not started.

## 2026-12-04 — Phase 6C: weather presentation and game feel

User approved merging 6B and starting 6C. Fast-forwarded `main` to `7abb5bf` and pushed; 6B's pending merge note above is superseded. Work is isolated on `codex/phase-6c`. Baseline: CI on `7abb5bf` passed 164/164 tests, import and compile check.

**Acceptance:** weather states visibly differ and transition smoothly; fire/frost line and HUD stay readable; warning/arrival/recovery each have one audible cue; save restoration rebuilds atmosphere without replaying alerts; presentation never changes simulation state. Complete spec 10's movement effect through Simulation only. Verify code via CI; rendered readability and listening require user-approved local QA.

**Built**
- Weather definitions hold snow, horizontal drift, fog/color, ambient/moon light, edge-veil and wind mix values. `WeatherPresentation` duplicates scene fog/overlay resources and reads effective weather each frame, including after loads. No volumetric fog or new shaders.
- Snowfall uses fixed world-space 350/650-flake pools, blending live material opacity and wind without resizing pools every frame. Clear skies remove both layers. The existing frost shader supplies a mild storm-edge tint behind HUD elements.
- `WeatherSfx` caches an original filtered-noise PCM loop with a blended seam. `WeatherAudio` eases gain/pitch and plays distinct warning/arrival/recovery cues once, ducking wind under cues. No third-party assets or dependencies.
- Weather name and wind movement hint in HUD; cold warning/discovery toast moved away from top status panels. Movement factors (1.0/1.0/0.95/0.90/0.85) apply once with terrain through the existing Simulation path.
- Seven new tests: full weather/terrain movement combinations after load; actual walking distance; presentation changes no sim state/shared resources; smooth transition and clear-sky reset; restored HUD/atmosphere with no replayed cues; exact alert counts; cached non-clipping PCM/loop seam.
- Opt-in `tools/weather_preview.tscn` captures seven 1280x800 comparison frames under ignored `.godot/weather_qa/`, then exits. It refuses headless/dummy output and must not be launched without permission.

**Verification:** [CI run 47430457513](https://github.com/mohi16/project-frostline/actions/runs/47430457513) on `bb99a2a` passed import, compile check and **171/171 tests**, with no `WARNING:` entries. Movement bot: all 11 plots in 837.0 s, zero deaths; preparation 98.0 s, zero deaths. Preview utility compile verification and rendered QA are pending. No local Godot process has been launched for 6C at this point. Asked permission for one muted, approximately 30-second render check; do not infer permission from elapsed time.

**Approved rendered QA:** the user allowed the muted render check. After a local headless import, one Mobile/Vulkan window on the GTX 1660 SUPER captured all seven states and exited. Inspected clear, snowfall, heavy snow, blizzard, warning, surge and critical-HUD images. Fog/snow differ, fire and ground remain visible, and status panels are legible, with no shader errors. The critical warning pulse needed a higher minimum opacity (now 0.85). The OS initially maximized the window, producing 1920x1009 frames, so 1280x800 still needs a bounded confirmation pass. The preview now forces windowed 1280x800, removes its fixture-only backpack animation artifacts, and supports `--quick` for two HUD frames (about eight seconds).

**Shutdown fix:** the render exposed two leaked audio objects at exit. A verbose headless main-scene launch identified the cached wind WAV/playback; letting its static script unload (`@static_unload`) removed the warning, verified with a repeated headless launch. Audio nodes also explicitly stop/clear streams when leaving the tree. CI now runs the main scene and fails on shutdown warnings/errors as a regression check. Source `.gd.uid` metadata generated by the import is retained; comparison PNGs and `.godot/` remain ignored.

**Shutdown fix, corrected (2026-12-05):** CI on `9660c50` failed the new launch check (`WARNING: 2 ObjectDB instances were leaked at exit`) although all 171 tests passed. The earlier `@static_unload` fix had only passed by chance: the leak is a race, not the static cache. Measured with repeated headless 10-frame launches: 7/8 runs leaked with the wind loop playing, 0/8 with it off, independent of the cache. A stopped looping playback is freed by the audio thread a few buffers later; if the engine quits first, the playback (and its stream) are reported as leaked. Fix: `WeatherAudio` does not start the wind loop when the audio driver is `Dummy` (no audio device, e.g. headless CI); the player still exists and its volume still follows the weather, so the presentation tests are unchanged. The exact CI launch command then passed 10/10 local runs. Recorded as a `shortcut:` in the code: add a delayed clean-quit path if the warning ever appears for players with real audio.

**Bounded 1280x800 rendered QA (user approved, 2026-12-05):** the first quick run still produced 1920x1009 frames: Windows maximized the new window despite the requested size. The preview now makes its window unresizable (so it cannot be maximized), re-applies the size once the window exists, and refuses to save a frame of any other size. A second muted quick run (`--audio-driver Dummy`, about 8 s) captured `05_warning` and `07_critical_hud` at exactly 1280x800. Inspected: surge countdown and advice, weather line, heat panel, cold warning, warmth seconds and bars are legible with no HUD overlap; fire, thawed ground and frost line stay visible through the surge fog. Only nit: world-space labels near screen edges are cut off, as expected for labels anchored to objects.
- User approved 6C; `codex/phase-6c` fast-forwarded into `main`.

## 2026-12-05 — Testing aid: jump to the Cold Surge

User request for playtesting. `ColdSurge.schedule_next_in(seconds)` moves only the next surge (rejected while one runs; weather and everything else keep their own time). `game/debug/debug_keys.gd` maps **F9** (warning now, full 3:00 countdown) and **F10** (surge now); it only processes in debug builds (`OS.is_debug_build()`), so release exports ignore the keys. Tests: sim command (warning, start, rejection, weather untouched) and both keys in the real scene.

## 2026-12-05 — Phase 7A: headless simulation, debug overlay, invariant sweep

Phase 7 split (proposed, like Phase 6): 7A headless simulation, debug overlay and invariant sweep; 7B the Phase 7 balance checks and Region 1 tuning; 7C Android smoke test, performance and renderer review, playtest script and checklist, gate.

**Pre-phase check:** CI on `main` (`e5cddf9`) green, 174/174.

**Built**
- `sim/economy/flow_tracker.gd`: per-resource, per-minute production, construction, heating and documented losses from ledger signals (fuel is the only consumption from storage, completion the only one from site inventories), sliding one-minute window, saved.
- `tools/headless_run.gd` + `tools/headless_sim.tscn`: headless runner (spec 15 step 1). Loads the real level, removes its sound nodes, stops the real-time tick; moves the player in straight lines at speed x movement multiplier (spec 16.3) and steps the game's own ExposureSensor and InteractionComponent at 60 Hz and the simulation at 10 Hz. Policies: prepares (reserve fires and surge fuel during the warning) and ignores the warning. Checks conservation, storage and backpack caps, non-negative stock and no over-delivery every tick; samples flows, heat, weather and vitals every 10 s; JSON + CSV report.
- `presentation/hud/debug_overlay.gd`: F3 overlay in debug builds with the spec 15 lines (stock/capacity, production, construction, heating, losses, net per minute; heat; fuel time; surge clock; player exposure). No maintenance column: nothing has material upkeep yet.

**Fixed along the way:** the runner first preloaded the level and was started as a `-s` script, which compiles game scripts before the `Sim` autoload exists; it now loads the level at setup and runs as a scene. Its callbacks kept the old simulation alive (fixed by dropping references at teardown), and a surge cue playing at the final tick leaked a playback (the runner removes sound nodes).

**Results (local headless runs, through the end of the first surge at 13:00):** both policies 0 invariant violations, 0 deaths, about 35 s of real time each. Milestones within 2% of the physics bot (calibration log in ECONOMY.md). Findings for 7B: the player who ignores the warning loses nothing in the surge (geothermal at 4.6 min covers it), and heating burns 4.3 wood in 13 minutes, far below the spec's 15-30% of early wood income.

**Tests added:** flow tracker (category split, exact one-minute window, transfers not counted, losses and net, save/load), headless runner (determinism, both policies through the first surge with every invariant), overlay lines. CI result: see the run on branch `phase-7a`.
- CI on `phase-7a` (`d2dfb61`): 183/183, identical headless results on Linux. User approved; merged into `main`.

## 2026-12-05 — Phase 7B: balance checks and Region 1 tuning

**Built:** runner milestones (warm shelter, first buried cache), wood income and heating up to geothermal, pre-surge snapshot at the warning and recovery time after the surge, and a round-trip probe in early-game snow. `tools/balance_checks.gd` evaluates the spec 14 checks and the pacing table; `tools/balance_report.tscn` prints them; `tests/game/test_balance_checks.gd` asserts them. `ConstructionSite.requires_surges` opens a plot after N Cold Surges.

**Baseline -> tuned** (full table in ECONOMY.md): heating share 6.1% -> 20.9%; geothermal 4.6 -> 14.6 min; the player who ignores the warning went from losing nothing to running out of fuel with the shelter and an outpost frozen and 4 zones lost, recovering 16.8 s after the surge; prepared player still loses nothing. Changes: geothermal opens after the first surge and costs 20/10; relays open after the shelter.

**Measurement fixes found while tuning:** the first round-trip probe ran the full interaction rules and delivered part of its load to an open plot (one 7.0 s "trip"); it now gathers with the same cycle/yield directly and unloads at storage. Check 5 first snapshotted at the surge's start, when the over-expanding player was already short, making recovery a meaningless 0 s; it now snapshots at the warning.

**Tests changed:** build-by-command fixtures open plots explicitly (plot order is game-layer logic with its own test); the unlock-order test now covers relays after the shelter and geothermal after the first surge.

**Open for the gate:** the efficient scripted player is faster than the spec's manual bands (wood 38.7/min vs 18-29, round trips 18-19 s vs 25-40 s, warm shelter 106 s vs 2-3 min); humans are expected 1.3-1.5x slower. Verify with real playtesters in 7C.

## 2026-12-05 — Phase 7C: Android check, performance, playtest script, gate

User asked to continue into 7C after 7B (7B committed and pushed on `phase-7b`; 7C branches from it).

**Android export smoke test: blocked, reported (spec 18 Phase 7).** Present: Android SDK (`%LOCALAPPDATA%\Android\Sdk`, build-tools 30.0.3/32.0.0/32.1.0-rc1, platforms android-31/32, configured in Godot's editor settings), JDK 17.0.2 (Godot's `java_sdk_path` is still empty), debug keystore. Missing: **Godot 4.7.2 export templates** (no `%APPDATA%\Godot\export_templates`), SDK **command-line tools**, and likely newer SDK platform/build-tools than 31/32 (Godot's export dialog lists the exact versions). No `export_presets.cfg` (gitignored by design; a credential-free template is to be committed when exporting starts). Nothing was downloaded or installed (spec 22).

**Simulation tick (spec 5.1 budget < 2 ms with 50 workers):** `tools/perf_probe.tscn`, headless, fully built Region 1 camp, 6000 ticks including a Cold Surge: mean 0.28 ms, p99 0.60 ms (during the surge: mean 0.37 ms, p99 0.71 ms), rare single spikes of 1-3 ms. No workers exist yet (Phase 8), so the 50-worker budget is not yet tested; current headroom is large. Measured on the development PC, not the integrated-graphics target.

**Rendering (spec 5.1: 60 fps at 1080p on Iris Xe class, < 300 draw calls, < 150k triangles) and renderer review:** pending. The same probe measures frame rate, draw calls and primitives with a window, which needs the user's permission. The development PC (GTX 1660 SUPER) is not the integrated-graphics target; the review decision (stay on Mobile or move PC to Forward+) waits for those numbers.

**Playtest:** `docs/PLAYTEST.md`: session script (minute by minute to 15:00), facilitator checklist, the spec's four gate questions plus three follow-ups, a results template per tester, and explicit pass criteria. **The gate itself is pending: it needs real playtesters.**

**Bug found by 7B's CI (fixed on `phase-7c`):** the physics playthrough bot completed only 3 of 11 plots. Traced to `InteractionComponent`: a buried cache that the thaw had **not yet revealed** was still chosen as a pickup target (priority 3, above gathering), the simulation correctly refused the pickup every time, and the player could not gather from trees next to it. Present since 5B; the new plot order sent players to the tree beside the north cache before the north relay thawed it. Fix: unrevealed caches are never pickup targets. Regression test: `test_buried_cache_does_not_block_gathering_next_to_it` (fails without the fix, passes with it). The `phase-7b` branch is superseded by `phase-7c`, which contains 7B, this fix and 7C.

**Paused (2026-12-05):** after the cache fix, the balance report showed the efficient player much faster (warm shelter 54 s, heating share 30.2%, first cache 158 s, geothermal 884 s); the next step would have been a wider clearing toward the spec's 25-40 s round trips. Manual playtesting then showed gathering itself is too passive, so the user prioritised a gathering redesign (separate branch `gathering-redesign`). Region 1 tuning resumes on top of the new gathering rates. The physics playthrough now waits at storage until geothermal opens (after the first surge) and passes: all 11 plots, geothermal 14.2 min, 0 deaths.

## 2026-12-06 — Gathering redesign (branch `gathering-redesign`)

User request after playtesting 7C: manual gathering was too passive. Trees and rocks now need an explicit tool action; forage stays automatic. Isolated branch from `phase-7c`; no further phase until it is playtested and approved.

**Built:**
- Data: `ToolDef` (`data/tools/`, starting axe and pickaxe only), harvesting fields on `GatherNodeDef` (tool, durability, pieces, progressive), drop pickup range/spread/speed in balance.
- Simulation: `Harvesting` (strike with per-actor cooldown, well-timed multiplier, drops as ledger inventories, collect as transfer, saved). `ResourceNodes.take_damage` (rocks crack per stage; trees fall and drop all logs).
- Game: `tool_action` input (left mouse, Space, right trigger); `HarvestComponent` (hold to swing, timed tap in the last 0.25 s for x1.5, early press forfeits, `step()` shared with scripted players); `InteractionComponent` collects logs/fragments by walking over them (after pickups, before storage) and pauses foraging while the tool is in use.
- Presentation: tool on the player with a chop animation, closing timing ring and input hint, logs and fragments on the ground (logs along the fall line, pop-in), tree lean/fall/sapling, rock shrink/rubble, chop/pick/crack/creak/thud/smash sounds, chips/dust/sparks, camera punch and rumble only on timed hits, falls and smashes; pickups fly from the log into the backpack stack.

**Decisions (also in GAME_DESIGN.md):** drops never decay; regrown stumps/rubble are harvestable again after one piece (the first version waited for full regrowth, which locked the rocks near camp for 6 minutes and sent the player 45 m for stone); the tool keeps its target while in use; two storm-felled logs start next to camp (felling the first tree took 9.3 s against the < 10 s first-resource target); outposts open after the first surge, and the scripted ignoring player skips reserve fires (see ECONOMY.md, re-measured section).

**Rates:** see ECONOMY.md. A relaxed player who only holds gets about the old per-node rate; timed taps are about a third faster.

**Tests:** 16 simulation harvesting tests (strike counts, cooldown spam, per-actor cooldowns, wrong tool, regrowth after one piece, partly regrown trees, capacity, emptied drops, yield multiplier, fall line, deterministic fragments, saves and pre-redesign saves) and 9 scene tests (fell and collect by walking, rock cracks while mining, forage stays automatic, trees/rocks need the tool, mashing is no faster, letting go mid-swing awards nothing, timed taps fell faster, full backpack leaves logs on the ground, start logs). Physics playthrough and headless runner chop with the held tool and walk over drops.

**CI** on `gathering-redesign` (`ce3d20a`): 210/210 and a clean main-scene launch; the physics playthrough matches the local run (all 11 plots at 921 s, 0 deaths).

**Playtest fixes:** the HUD storage line is titled and the backpack line lists its contents (storage amounts were read as the player's own); plot labels hang just under their ring as the camera sees it (they floated 2-4 m up and looked attached to whatever stood behind the plot). User request for later: replace many texts with icons (ROADMAP, Phase 13).

**Approved** by the user after the manual playtest; `gathering-redesign` (with 7B and 7C underneath) merged into `main` at `2246d35`, CI green. Phase 7 continues: Region 1 tuning, rendering measurement, then the playtest gate.

## 2026-12-06 — Phase 7D: Region 1 pacing

User approved the gathering redesign and chose to finish Phase 7 before Phase 8 (branch `phase-7d` from `main`).

**Problem:** every check passed, but the efficient player reached the first warm shelter in 54 s, about 75 s at human speed, against the spec's 2-3 min. The pacing test only had upper bounds, so it could not catch a milestone that came too early.

**Changes:** basic shelter 12/4 -> 24 wood / 8 stone; heat relay 20/15 -> 16 wood / 12 stone (keeps the first cache inside 3-5 min). The pacing test is now two-sided for player-paced milestones at human speed (scripted time x 1.4, the midpoint of the 1.3-1.5 estimate). Results in ECONOMY.md (Phase 7D): warm shelter 90.6 s (127 s at human speed), first cache 159.5 s (223 s), heating share 21.8%, geothermal 824.8 s, prepared player loses nothing, ignoring player loses 2 zones and recovers at once. Physics bot: shelter 102 s, all 11 plots by 957 s, 0 deaths.

**Tests changed:** fixtures that pushed a whole building cost through one 12-unit backpack now deliver in backpack-sized loads; expectations derive from the building data instead of hard-coded 12/4 costs.

**CI** on `phase-7d` (`008aeae`): 210/210, physics playthrough identical to local. **Approved** by the user and merged into `main`.

**Next in Phase 7:** the rendering measurement (needs a window: ask first), then the playtest gate with outside testers (docs/PLAYTEST.md).

## 2026-12-06 — Phase 7E: rendering measurement (spec 5.1)

User allowed the windowed probe. `tools/perf_probe.tscn` at 1920x1080 (window 1920x1071), fully built Region 1 camp during a Cold Surge, Mobile renderer, GTX 1660 SUPER (development PC, not the Iris Xe target). The probe disables vsync while measuring so the frame rate shows headroom.

| | Measured | Budget |
|---|---:|---:|
| Mean fps / worst frame | 715 / 2.4 ms | 60 fps |
| Triangles per frame | 22,776 | < 150,000 |
| Draw calls per frame | 236 (270 before the flat-shadow pass) | < 300 |
| Sim tick during surge (mean / p99) | 0.36 / 0.55 ms | < 2 ms (50 workers, not yet testable) |

**Probe bug found and fixed:** the first run reported 780 draw calls. The probe built the camp by delivering through the player's backpack while the player node was disabled, so each delivered unit left a backpack block frozen mid-flight (about 250 of them), each drawn and shadowed. The probe now delivers from storage.

**Flat shadows:** flat meshes (ground, plot rings, roads, foundations, logs on the ground, particle chips) cast no visible shadow from the high moon but cost shadow-pass draw calls; `presentation/vfx/flat_shadows.gd` (last node of the main scene) and the drop/burst code switch it off: 270 -> 236.

**Renderer review:** stay on Mobile. All budgets hold with large frame-time headroom on this PC; re-check on integrated graphics or a Steam Deck when one is available (frame rate there is unmeasured).

## 2026-12-06 — Phase 7 gate deferred, Phase 8 started

User asked to continue with the phases after 7E. **The Phase 7 playtest gate (spec 18: "Do not start Phase 8 until the gate passes") is still pending**: it needs at least five outside testers (`docs/PLAYTEST.md`). Deferred at the user's instruction; its result still decides whether the core loop needs fixing before more content.

Phase 8 split: **8A** survivors, population, housing, food consumption; **8B** workers (professions, lumber camp, task scheduling, navigation, physical transport through the same harvesting rules); **8C** fishing station, workers and cold/Cold Surges, productivity modifiers. Stop after each.

## 2026-12-06 — Phase 8A: survivors and population

**Built:** `Population` (sim): survivors as thaw-revealed points, rescue rules (free bed, 2 minutes of stored food for the grown settlement), housing from finished buildings (`BuildingDef.housing`, shelter 2), eating 2 food/min per person from storage with exact per-tick accumulation, gradual shortage (efficiency 1.0 -> 0.5 over 180 s, recovers the same way, `is_starving` at the floor), saves. `ThawDiscoveries.register_point`, `ConstructionLedger.get_completed_sites`, `FlowTracker.EATING`. Game: `SurvivorSpot` (figure in an ice block, label says what is missing), RESCUE in the interaction priority (after delivery). Presentation: settler figures walk home to the nearest finished shelter and potter about; HUD settlers/beds/eating line and an out-of-food warning; overlay eating column and people line. Three survivors in Region 1 (far north, south, spring).

**Decisions:** see GAME_DESIGN.md (survivors in the ice, rescue rules, player eats once anyone joined, shortage without deaths). Settlers have no jobs until 8B.

**Tests:** 7 simulation tests (thaw reveal, beds, food requirement, no eating before anyone joins, exact eating and flows, shortage ramp and recovery, saves) and 5 scene tests (frozen until thawed, rescue by walking up and walking home, waits without a bed or food and says why, level has three survivors).

**CI** on `phase-8a` (`6f2b838`): 222/222. **Approved** by the user and merged into `main`; 8B starts.

## 2026-12-06 — Phase 8B: workers

**Built:** `ProfessionDef` (lumberjack), lumber camp plot (after relay 1), `Workforce` (auto-assignment, states, bounded productivity, worker ledger inventories, saves), `Harvesting.strike` speed, `Worker` / `TaskScheduler` / `PathPlanner` in the game layer (claim, walk, chop, collect, carry, unload through the same rules as the player), third reserve fire. HUD shows how many settlers work; overlay lists workers. The headless runner steps the scheduler with its own clock.

**Tuning:** the worker delivered about 15 wood/min at base productivity 0.4. Base 0.16 gives 8.0/min including transport (spec 12: 6-10; measured as delivered plus carried, see the worker fixes below). At that base the old clamp (base x modifiers bounded to 0.1-2.0) would have flattened hunger and chill, so the bound now applies to the modifiers only, as spec 12 words it.

**Bot fix:** the physics bot and the headless runner treated any free pack room as room to gather. With 11.811 of 12 stone they kept trying to gather a whole fragment instead of delivering, a pre-existing stall that the extra 8B plots exposed when the playthrough ran after the balance checks (9 of 13 plots in 20 min). Gathering now needs room for one whole unit. The playthrough still depends on which tests ran before it (also on `main`: storage expansion 320 s in the suite, 399 s alone); not investigated further.

**Worker fixes (after the roadmap review, before approval):** workers collect only drops they felled (`Harvesting` records the felling actor per drop, saved), so they never take the player's or the storm-felled logs; a status label over each worker; full storage is a visible state (the last unload failed). Without the storm logs the rate fell to 6.4/min, so base productivity went 0.15 -> 0.16.

**Tests:** 5 workforce simulation tests, 6 scene tests (no worker without a settler; rate, produced-once conservation and storm logs untouched; the player fells the claimed tree: the worker moves on and leaves those logs; full storage keeps the load and says so, then unloads; an unheated camp stops a carrying worker in place with its load, which it delivers once heated; starving stops the worker in place). CI on the first push: 230/230; full suite after the fixes 233/233 locally.

**CI** on `phase-8b` (`c19bff1`): 233/233, worker rate and physics playthrough identical to local. **Approved** by the user and merged into `main`; 8C is next. Numbers in ECONOMY.md (Workers).


## 2026-12-06 — Roadmap reorder (user decision)

After a design review the user adopted a new build order (spec 18 and ROADMAP.md updated): 8B, 8C, **8D readability pass** (resource icons, worker statuses, objectives, building requirements, production/demand feedback, dev-only quick save/load), **then the deferred Phase 7 playtest gate** with 5+ outside players, then 9, 10, 12 (exploration before wildlife), 11 (only if it improves the core loop), Region 1 completion, 13, external demo testing, 15, 14. Phase numbers stay as names.

**Why:** the systems now exist; the open risk is whether they combine into a game people want to keep playing, which only players can answer. Exploration gives the time automation frees up a purpose; the cold is already the antagonist. Design rule added to the spec: every mechanic must strengthen the frost line loop (warmth is territory, territory is opportunity, opportunity creates new responsibilities).

**Carried into later phases:** 8C must leave the settlement a food surplus (the spec's 8 food/min fisher feeds exactly four with nothing spare) and a manual way to recover; Phase 9 adds a synthetic 50-worker stress test (sim tick and draw calls, 236 of 300 used today). 8B also gets three worker fixes before approval: workers collect only logs from trees they felled, a status label over each worker, and a visible storage-full state.

## 2026-12-06 — Developer shortcuts for manual testing

User asked for faster manual testing. Debug builds only (`game/debug/debug_keys.gd`), listed on the F3 overlay: **F1** +50 wood/stone/food into storage (up to capacity), **F2** finish every open plot (materials produced into a debug inventory, then delivered, so completion and plot unlocks run through the normal command; one level per press), **F4** fast-forward 5 game minutes (`Engine.time_scale` 16x scales process and physics deltas alike, so player, workers and simulation stay in step; back to 1x afterwards, F4 again stops). F5-F8 are left alone because the Godot editor uses them to run and stop the game. Walking during a fast-forward moves the player in 16x larger physics steps; stand still.

**Tests:** three scene tests in `test_debug_keys.gd` (resources added; open plots complete; 5 game minutes pass, physics time matches simulation time, speed returns to 1x).

**CI** on `dev-tools` (`9f9ca0e`): 236/236. Merged into `main` at the user's instruction (auto-approve from here on).


## 2026-12-06 — Phase 8C: fishing, workers and the cold

**Built:** frozen lake with two ice holes (tool nodes like rocks, food pieces), ice rod in the starting tools (the player can fish by hand), fisher profession and fishing station (opens after the south relay and the first Cold Surge), fish on the ground and a rod in the hand. `WeatherDef.outdoor_productivity` (heavy snow 0.85, blizzard 0.6, surge 0.25) applied in `Simulation._apply_weather` to `Workforce.weather_multiplier` inside the bounded modifiers. Workers report their position; a worker beyond the frost line during a surge is `SHELTERING` (saved) and walks to the nearest shelter; during a surge only thawed nodes are claimed. A stopped worker first carries its load to storage. Worker status text comes from the profession (Chopping / Fishing, tree / fishing hole).

**Decisions:** see GAME_DESIGN.md (fishing as a tool node, station after the first surge, workers and cold). Bots now build geothermal first when it is open (otherwise the fishing station, earlier in id order, pushed geothermal to 945 s). The lake skips scattered props on the ice; it sits where none fall, because removing one far tree had changed the bots' early routes (warm shelter 79 s instead of 90 s).

**Measured:** fisher 9.1 food/min (4 eaters need 8), lumberjack 8.0 wood/min. Spec 14 checks unchanged from 8B: warm shelter 90.4 s, first cache 159.1 s, heating share 24.8%, geothermal 838.6 s, max identical gathering 0.69 min, prepared player loses nothing, ignoring player loses relays 1-2 and the camp freezes, recovered at once. Physics bot: all 14 plots by 1037.2 s, 0 deaths; surge preparation 91.1 s.

**Tests:** 2 workforce simulation tests (weather and the surge's 0.25x; sheltering on frozen ground until the surge ends, saved), 4 fishing scene tests (holes need the rod; fisher rate and conservation; the player fishes by hand; the fisher on the frozen lake shelters during a surge and returns after), worker scene tests updated (a stopped worker carries its load home first). Full suite 242/242 locally.

**CI** on `phase-8c` (`2a1848f`): 242/242, rates identical to local. Merged into `main` at the user's instruction (auto-approve); 8D next.

## 2026-12-06 — Phase 8D: readability pass

**Done so far on `phase-8d`:** original SVG icons (`assets/icons/`: wood, stone, food, heat); HUD storage and backpack lines with icons and net change per minute; plot rows under each building name (icon + "5 more (3/8)", plus "uses N heat" for heated buildings); objectives extended to the Region 1 flow (relay, rescue, lumber camp, storage, surge, geothermal, fishing station); rod hint "Hold ... to fish"; out-of-food hint mentions fishing. New tests: plot rows (icon per material in id order, then heat; "uses 1.0 heat"), HUD storage line (icons, "+6/min"), objectives cover the Region 1 flow. Full suite 245/245 locally; balance numbers unchanged from 8C.

**Moved to Phase 10:** the dev quick save/load. Loading happens after the world's nodes register, and drops, workers, survivors and plots only rebuild from signals a load does not emit; making the game layer rebuild from a save is Phase 10's job. F1/F2/F4 cover fast setup meanwhile.

**CI** on `phase-8d` (`1dd7e1f`): 245/245. Merged into `main` at the user's instruction (auto-approve).

**Next:** the Phase 7 playtest gate (docs/PLAYTEST.md) with at least five outside players. It needs people, so development stops here until its results are in.

## 2026-12-06 — Phase 7 playtest gate passed

The user ran the playtest gate (docs/PLAYTEST.md) with outside players after 8D and reported that the testers passed. Per-tester results, milestone medians and quotes have not been recorded here yet; add them when available so Phase 9 can tune against real player times (spec 14: humans ~1.3-1.5x the scripted player). Note: the session script still described the pre-Phase-8 slice (stop at 15 minutes); survivors, workers and fishing were not part of its checklist.

Next by the revised order: Phase 9, full economy simulation.

## 2026-12-06 — Phase 9A: economy simulation step 2, and a Phase 13 slice

**Built:** three archetypes in the headless runner (casual, ignores_heating, stockpiles) next to prepares / ignores_warning; per-tick measurements (time at zero / full and average stock per resource, heat and food shortage share, worker utilization, first survivor and first worker) and warnings for persistent shortages, surpluses and bottlenecks, written to the JSON/CSV reports. Balance checks gain the Phase 9 survivor and worker milestones; the fishing test checks that one fisher feeds 3-5.

**Player model:** the scripted players now follow the goals: rescue a survivor who can join, keep food in storage, build a workplace only when a settler is free. Before that the bots built an empty lumber camp first and let their settlers starve: first survivor 399 s, first worker 477 s, worker utilization 29%.

**Tuning:** the west reserve campfire opens after the shelter instead of after storage expansion: the campfire alone could not heat shelter, two relays and the lumber camp, so the first worker stood in an unheated camp. Results in ECONOMY.md (Phase 9A): first survivor 240.9 s, first worker 329.1 s, utilization 79% for the prepared player; every archetype plays through the first surge with no deaths and no broken invariants. Food shortages (8-14% of the run) are the next pressure.

**Phase 13 slice (user request, icons instead of text):** the heat panel leads with the heat icon and shows fuel with the wood icon (rich text, right-aligned).

**Tests:** archetype test (invariants, no deaths, step 2 fields), fisher-feeds check, heat panel icon. Full suite 246/246 locally.

**CI** on `phase-9a` (`2b03290`): 246/246. Merged into `main` at the user's instruction (auto-approve).

## 2026-12-06 — Phase 9B: two more archetypes and the 50-worker stress test

**Built:** automation_heavy and over_recruits archetypes (ECONOMY.md); `tests/game/test_worker_stress.gd`: 50 settlers at a synthetic 50-slot camp in the real level, stepped like the headless runner, with budgets for the tick (2 ms, spec 5.1) and the workers' frame step (4 ms).

**Found and fixed by the stress test:** the HUD rebuilt its text inside every ledger signal, so eating and every worker transfer did presentation work inside the simulation tick (1.34 ms with 50 settlers); it now marks itself dirty and refreshes once a frame (0.28 ms). Idle workers rescanned every node and re-sorted every drop each frame (7.96 ms for 50); they now look for work once a second, staggered per settler, and search drops only after their own strikes dropped pieces (0.81 ms mean, 1.57 ms p99). Lumberjack rate after the change 7.8 wood/min.

**Not done:** production upgrades do not exist yet, so their payback check (spec 14, Phase 9) waits for them.

**Tests:** archetype test covers all seven archetypes; stress test. Full suite 247/247 locally.

**CI** on `phase-9b` (`3c121a1`): 247/247 (stress on the CI runner: tick 0.12 ms, worker step 0.41 ms). Merged into `main` at the user's instruction (auto-approve).

## 2026-12-06 — QOL Update 1, QOL-A: playtest 1 bugs

The first outside tester's feedback became "Frostline QOL Update 1" (user plan, subphases QOL-A to QOL-G, each stopping for approval; it takes priority over new content). All 16 reported problems are in `docs/FEEDBACK_REGISTER.md` with phase and status. Quick fixes made before the plan arrived (near-only labels, delivery delay, building purposes, a "Plots need" line) are parked unmerged on `playtest-fixes-1` for QOL-B/D/F.

**QOL-A results** (details, reproduction and verification in the register):
- **FB-07 endless deposit sound: fixed.** Two causes: fuel top-ups moved the slivers the fires burn each tick (a real transfer, so the sound played, of an invisible amount); and with whole units, storage handed the fresh top-up straight back (200 deposits in 30 s). Top-ups move whole units; storage hands out only whole units above the fuel reserve.
- **FB-09 supply cache: not a functional bug.** Pickup is partial by design and stops when the backpack is full or storage has no room; nothing said so. The cache label now says it is loot and, close by, shows the backpack's fill or why nothing moves.
- **FB-10 settler movement: fixed.** Idle settlers walked through the shelter's walls (a third of their time inside its footprint); new workers appeared at the workplace. Settlers now wander on a ring around the shelter; new workers start beside it and walk to work.

**Side effects found by the suite:** workers now unload into storage only whole units (with the fires freeing slivers of room, a nearly full storage took a sliver per tick, like FB-07). The fisher surge test stands the fisher on clearly frozen ice: walking in from the shelter, it stood on the side of the near hole that the south relay thaws, so it kept fishing (correct by the rules).

**Tests:** `test_interaction_bugs.gd` (5), `test_settler_movement.gd` (2). Full suite 254/254 locally after these two fixes.

**CI** on `qol-a` (`556d2be`): 254/254. **Approved** by the user and merged into `main`.


## 2026-12-06 — QOL-B: intentional interactions

**Built:** input actions `interact` (E / gamepad A), `inventory` (Tab / gamepad Y, used from QOL-C), `heat_overlay` (H, used from QOL-D). `InteractionComponent` reworked: one highlighted focus by priority, then facing-weighted distance; hold interact to deliver, use storage, take a cache or the dropped pack; press to rescue or inspect; a held interaction is locked to its target and the next needs a new press (`awaiting_release`). Automatic: cancel (hold C), drops on the ground, foraging. A ring marks the focus (warm: E acts, grey: information); the HUD shows a prompt at the bottom and, after inspecting, what the building is (`BuildingDef.purpose`) and how it is doing. Spec section 7 revised.

**Scripted players:** `InteractionComponent.step(delta, held, pressed, cancel)`; the headless runner and `tests/helpers/auto_interact.gd` hold interact and let go when a held interaction ends. Pacing unchanged (warm shelter 90.4 s, first survivor 240.7 s, first worker 309.1 s, geothermal 846.1 s, heating share 24.1%).

**Tests:** `test_intentional_interaction.gd` (7). Full suite 261/261 locally. Not checked in a game window yet.

## 2026-12-06 — QOL-C: inventory and storage

**Built:** storage panel (E at the depot): per resource take/put 1, 5 or all, "Put everything in storage", "Take what open plots need", the fuel reserve shown ("10 kept for fires") and taken only with "Take fuel reserve too"; every refusal says why (backpack full, no room in storage, kept for the fires). Inventory panel (Tab / gamepad Y): backpack contents and capacity, drop 1 or all (`Harvesting.drop_from`: a transfer onto the ground as a normal pickup, landing beyond the pickup range). Open panels freeze the player; close with the same key, Esc / B or Close. `StorageCommands` (game layer) sends every move through the ledger. The HUD shows the highlighted plot's materials: delivered of total, still needed, carried, in storage above the reserve.

**Balance:** backpack 12 -> 24 (provisional, FB-06); basic shelter 24/8 -> 30/10 to keep the warm shelter at about 2 minutes (table in ECONOMY.md). Stone round trips drop to 19.9/min (nearby rocks empty faster); noted for the next balancing pass.

**Tests:** `test_storage_and_inventory.gd` (8, including the acceptance case: a pack of food is deposited (and the rest dropped when food storage is full), the shelter's stone and wood taken in one click, and delivered); QOL-B tests updated (E at storage opens the panel); four tests that assumed a 12-unit backpack now derive amounts from the capacity. Full suite green locally (265 passed in the full run, the 4 fixed files re-run: 43/43). Not checked in a game window yet.

**CI** on `qol-c` (`e844fec`, includes QOL-B): 269/269. QOL-B and QOL-C **approved** by the user and merged into `main`.

## 2026-12-06 — QOL-D: compact HUD, contextual labels, heating overlay

**Built:** compact permanent HUD (top bar: storage, heat used/capacity, settlers, backpack; weather; objective; alerts only while they apply, the most urgent heat problem as one line); warmth and health bottom left; one bottom-centre column for toast, warning, inspect, plot details and prompt. Details (fuel, demand, shortages, settlers, net flows) in a panel shown with the heating overlay (H, `ViewOptions.heat_overlay`), which also shows the fires' circles (hidden by default) and coverage rings with relay links (`presentation/vfx/heat_overlay.gd`). All HUD text wraps inside containers. World text only near the player (plot names 14 m, rows at 5 m or focus, frozen 20 m, survivors and caches 8 m, workers 10 m).

**Tests:** `test_hud_layout.gd` (4: no clipping or overlap at 1280x800, 1422x800, 1280x1024 with everything showing; compact HUD; H; near-only labels); two HUD tests updated. Targeted tests pass; at the user's instruction the full suite runs once after all QOL subphases. **Approved** by the user; merged together with the remaining QOL subphases.

## 2026-12-06 — QOL-E: settlers and buildings you can read

**Built:** settlers overview in the Tab panel (job, workplace, activity, load or idle reason) with assignment buttons; `Workforce.assign` / `unassign` (load to storage first, refused if it does not fit; settlers taken off work stay idle; saved). Status wording follows the plan (bringing wood to storage, delivering, waiting for storage space, returning to / sheltering from the surge). Idle settlers stand by the shelter with a reason label instead of wandering. Workers hold their tool and swing it while working, bob while walking. Distinct placeholder silhouettes for lumber camp, fishing station, storage expansion and depot, shelter, geothermal (`building_identity.gd`).

**Tests:** `test_settlers_and_buildings.gd` (6); worker test updated for the new wording. Targeted tests pass (6/6, workers 6/6, settler movement 2/2); the full suite runs after QOL-F. **Approved** by the user. Draw calls not re-measured (needs a window): about 25 extra meshes on finished buildings plus worker tools.

## 2026-12-06 — QOL-F: guided progression and onboarding

**Built:** actionable objectives (`Objectives`, game/ui): the goal plus sub-objectives with quantities (per material delivered of total, carried, spare in storage, still to gather) and the next priority ("gather 10 stone (you have enough wood)"); closed plots say what opens them. The objective's place gets a light column for 8 s when a goal starts and on O (gamepad d-pad up); off screen, a small edge arrow with the distance (`ObjectiveMarker`). Eleven contextual tips (`Tips`), one at a time, once each, closed by doing the thing or X (gamepad X); urgent ones (surge, fuel) take over and the replaced one returns later. The fuel tip explains that fires burn stored wood, shows the endurance live and waits until the player stores wood. Spec section 7 gains "Guidance".

**Decisions:** tips live in the game layer (they watch panels and player actions), text included; the tutorial steps stay sim-derived. Tips are not saved: there is no game save until Phase 10. The gather tip closes on the first pickup, not on produced wood (the game starts with 4 wood already produced, so the old `gather_wood` step is skipped in a new game; unchanged).

**Tests:** `test_objectives_and_tips.gd` (5); `test_hud_layout.gd` also shows the objective lines and a tip, and checks the top and survival columns against each other; `test_intentional_interaction.gd` searched only the HUD's direct children for the prompt (broken since QOL-D moved it into the bottom column; found now). Two `test_construction.gd` tests read plot text from far away (empty since QOL-D's near-only labels); they now stand the player at the plot.

**Full suite** (first since QOL-C, at the user's instruction): 282/284, the 2 above fixed and re-run (12/12). Not checked in a game window.
**CI** on `qol-f` (`04b1e66`, includes QOL-D and QOL-E): 284/284. QOL-F **approved** by the user; QOL-D, E and F merged into `main`. QOL-G (independent playtest) is next and is the user's.

## 2026-12-06 — QOL-H: storage panel redesign (FB-17)

**Why:** reviewing the QOL-C storage panel, the user judged it an administrative form (18 per-resource transfer buttons, default Godot widgets) and asked for a survival-game inventory before any new gameplay.

**Built:** `assets/ui/frostline_theme.tres`, a reusable Theme (dark slate-blue panels, muted amber accents, thin frosted borders, hover / pressed / focus / disabled states; variations ResourceCard, AmountToggle, PrimaryButton, IconButton, TitleLabel, HeaderLabel, QuantityLabel, CaptionLabel, WarningLabel, InsetPanel). Both menu panels use it. The storage panel shows Settlement and Backpack columns of resource cards (icon, name, quantity, capacity, an arrow toward where it goes); a click moves the shared amount (1 / 5 / All), Shift-click moves all, dragging a card onto the other column moves it too. Disabled cards are dimmed with the reason as tooltip. One "Deposit everything". Fuel in its own row (stored, kept for fires, endurance, warning colour below the reserve); "Take anyway" only after a refused withdrawal of the reserve (the checkbox is gone). Panels fade and scale in (0.14 s) and out (0.1 s) over a dimmed backdrop; the destination card glows briefly after a move. Transfer sounds come from the existing ledger feedback. New low-poly SVG icons for wood, stone, food, heat, storage, backpack, plus arrow and close. Gamepad A no longer closes the panel (it is also ui_accept, so it pressed and closed at once); B / Esc / E close.

**Decision:** there is no construction menu yet (plots are fixed places in the world), and taking from storage needs the player at the depot. So "Take what open plots need" stays in the storage panel as a construction strip that only appears while open plots need something storage can spare ("Open plots need [wood] 4  [Take for plots]"). Revisit when a construction menu exists.

**Tests:** `test_storage_and_inventory.gd` (10: card click with 1 / 5 / All, no per-resource buttons, disabled states, Deposit everything, drag and drop, reserve override only after a refusal, plots strip), `test_hud_layout.gd` (storage panel at its fullest fits 1280x800, 1422x800, 1280x1024). Targeted: storage 10/10, HUD layout 5/5, interaction 7/7, objectives and tips 5/5, settlers 6/6, architecture 2/2. Rendered review frames with `tools/ui_preview.tscn` (window, with the user's request) in `.godot/ui_qa/`.
**CI** on `qol-h-storage-ui` (`4242fb4`): 287/287. **Approved** by the user after the screenshot review; merged into `main`.

## 2026-12-06 — Character A: shared survivor figure (docs/CHARACTER_BRIEF.md)

**Process:** the user asked to start the brief now, before the QOL-G results are recorded, and chose the KayKit option. At the user's explicit request (overriding the brief's "the user downloads"), Claude downloaded the free tiers of KayKit Adventurers 2.0 (12 MB) and KayKit Character Animations 1.1 (14 MB) from Kay Lousberg's itch.io pages; both License.txt files say CC0. Only the used files are in the repo (ASSETS.md), through Git LFS (`*.glb`, `*.bin` added).

**Built:** `CharacterVisual`: one rig, one animation library (General, MovementBasic, Tools, Simulation clips), one merged skinned surface and one material per look (one draw call plus shadow), LODs generated at load, recoloured atlas per look. Player = hooded rogue in muted ochre (face mask left out so a face shows); workers and idle settlers = the ranger with scarf and cape coloured by profession (lumberjack teal-grey, fisher slate-blue, settler muted brown); unrescued survivors = the rogue in worn grey, Idle_B. Replaces the capsules in the player, worker and survivor scenes and the idle settler figures; colliders unchanged. Attachment points RightHand, LeftHand, Back, Head. The idle keeps playing while the player node is disabled by an open menu.

**Deviations, for approval:** (1) about 6.9k (player), 8.9k (worker), 7.6k (survivor) triangles at full detail against the brief's ~5k; Godot's generated LODs reduce this at distance, not yet measured with a window (perf probe). (2) The Barbarian (bare chest) was replaced by the Ranger for workers. (3) The game has no day/night cycle; it is moonlit throughout, so every frame is the night check. (4) The player's backpack and the tools stay the old primitives until Character C, as the brief schedules.

**Tests:** `test_character_visual.gd` (3: one surface, attachments, idle and height per variant; recolouring keeps skin; scenes use the figure, collider unchanged). Targeted: character 3/3, survivors 5/5, workers 6/6, worker stress 1/1, settler movement 2/2, player 19/19, architecture 2/2. Rendered review frames with `tools/character_preview.tscn` (window, with the user's permission) in `.godot/character_qa/`; the first render showed the player too dark and in the rest pose while frozen, both fixed and re-rendered.

**CI** on `char-a` (`ea807c7`): green. Waiting for the user's visual approval; not merged.

## 2026-12-06 — Character B and C: animation, loads, tools, breath

**Why:** the user reviewed Character A ("the characters don't have animations") and asked to add them and continue with the phases. B and C were built together on one branch, `char-bc`, stacked on `char-a` (one commit; the shared files changed for both).

**B (animation):** `CharacterVisual` now runs an AnimationTree: idle / Walking_A / Running_A blended by the figure's measured ground speed (distance over 0.1 s windows, so it is right whether the body moves in physics ticks or frames); gait playback = actual speed / authored ground speed at the figure's scale. Authored speeds were measured from the planted foot's travel in the clips (walk 0.80, run 3.06 model units/s) and `test_character_animation.gd` measures them again. A looping task replaces locomotion: the player's Chopping / Pickaxing are held to the HarvestComponent's strike cycle (`task_phase` = swing progress; phase 0 is the clip's hit, measured at 0.46 s of 1.33 s and 0.28 s of 0.93 s), waiting wound up (phase 0.9) until the next swing; fishing loops freely. Workers loop the tool clip at one cycle per game strike (swing time / productivity), sit during a Cold Surge, pick up and unload with one-shots, hold their arms for a load on the way to storage. One-shots (deliver, pick up, cheer, rise) play on the whole body or the upper body while walking. The player shivers when exposed at or below warmth_critical. Death: a presentation-only copy plays Death_A at the death spot and sinks away after 4 s; the real player, moved instantly by the game as before, plays Spawn_Ground. Rescued survivors cheer for 1.6 s, then walk to the shelter; frozen survivors hold still until thawed, then shiver. The tool sits in the RightHand attachment and swings with the arm (the old tween swing is gone). Facing turns smoothly; a chopping player faces the target. All drivers only read state; ledger and death signal handlers only set flags.

**C (loads, tools, cold):** carried resources show as `LoadPieces`: a log, a rough stone or a crate per 3 units, two columns up the back (a full 24-unit pack is 8 pieces, below the head and inside the body's width), for the player and workers. The last used tool hangs diagonally on the back while the hands are free (`stow()`, rig rest space). `BreathPuffs` at the mouth while exposed (player) or on frozen ground (workers): base 0.45, heavy snow 0.75, blizzard and Cold Surge 1.0.

**Assets:** KayKit's one-handed axe replaces the two-handed one (removed). The free pack has no pickaxe or rod: those are placeholder shapes in the hand-slot convention (`ToolModels`, marked as a shortcut until Phase 12 tool art).

**Not done / deviations:** foot sliding not checked visually yet (frames not rendered); worker swings match the strike rate but not the exact phase (workers have no strike signal); no off-screen animation throttling; triangle budget unchanged from Character A; the run clip is used at the player's normal speed (no sprint mechanic added).

**Tests:** new `test_character_animation.gd` (5), `test_character_load.gd` (3); updated `test_settlers_and_buildings.gd` (lumberjack plays the chop loop with the axe in hand), `test_gathering.gd` (pieces per 3 units), `test_survivors.gd` (walk home after the cheer). Targeted runs: character animation 5/5, character load 3/3, character visual 3/3, gathering 16/16, settlers 6/6, workers 6/6, worker stress 1/1, survivors 5/5, survival 10/10, player 19/19, fishing 4/4.

**Rendered review (with the user's permission):** `tools/character_motion_preview.tscn` strips in `.godot/character_qa/` (walk, run, chop, mine, shiver and breath, death, respawn rise, worker chop, backpack 0/25/50/100 %, breath clear vs Cold Surge). The first render showed breath as hard white squares (now soft round clouds), the load pieces hidden behind the hood (the load now sits on the pack's back face, pack lightened from near-black to leather brown), and two framing problems in the tool itself (HUD and an ice block in view). Fixed and re-rendered. Foot sliding cannot be judged from stills; the gait rate follows the measured clip speeds.

**CI** on `char-bc` (`6b872e3`): 298/298. Character A, B and C **approved** by the user and merged into `main`. Next: Phase 10 (persistence), per the build order.

## 2026-12-06 — Phase 10: persistence and reliability

**Built:** a versioned save envelope (`SaveFormat`, sim layer): JSON only, size limit before parsing (10 MB), format and version check with a migration table (empty at v1), and full validation before anything is restored: every section's structure and types, value bounds (amounts, ticks, coordinates, health and warmth up to their maxima), id format, every referenced id registered by the world (sites, gather nodes, survivors, caches, points, roads, weather states, inventories), ground drops matching ledger stock, no settler listed twice. `SaveGame` (game layer): fixed slots `slot_1..3` and `autosave` under `user://saves/`; atomic writes (.tmp, read back and compared, previous save to .bak, rename); reading tries the save, a complete .tmp left by an interrupted swap, then the .bak, and says why newer ones were skipped. Loading validates against the running world first (so a bad file changes nothing), then resets the Sim and reloads the level; `SaveLoader` sits in main.tscn after every node that registers level data and before every node that reads state at start, applies the save, emits `Sim.loaded` (plots and gather nodes redraw), then restores the player's position and facing and the tips already shown. `Autosave` every 3 minutes and on window close (off in headless runs). Esc with no panel open opens the game menu: three slots with the time they were saved, Save / Load, the autosave (load only), Resume, Quit (autosaves first). The development quick save/load moved here from 8D is covered by this menu.

**Decisions:** loading reloads the level rather than patching live nodes: the level's own registration stays the single source of static data, and the node order makes readers start from the loaded state, so only plots and gather nodes need a redraw. Workers come back at their workplace (their walking position is not saved); everything they carry and their jobs are restored. Overwriting a slot asks nothing: the previous save of that slot stays as its .bak. No F-key shortcuts (F5-F8 stay free for the editor, F9/F10 are debug keys).

**Tests:** `test_save_load.gd` (5): a game in progress (fire, shelter, relays, lumber camp with a worker, a settler, logs on the ground, thaw, weather and surge timers, a loaded pack, the player's spot, tips seen) saved and loaded through SaveLoader restores every system's state exactly and the same number of workers, settler figures, drop pieces, pack pieces and buildings; interrupted writes (half-written .tmp, crash between renames, damaged save) keep the last valid save; ten kinds of invalid saves plus non-objects, newer versions, oversize files and bad slot names are rejected and leave the running game untouched; Esc menu save/load; a save of that game takes about 12 ms (budget 50 ms). `test_hud_layout.gd` checks the game menu at 1280x800, 1422x800, 1280x1024. `tools/save_smoke.tscn` saves, changes and loads through the real path (SaveGame.load_slot reloads the current scene) headless; passes locally and runs in CI. Targeted: save/load 5/5, HUD layout 6/6, storage 10/10, interaction 7/7, construction 29/29, gathering 16/16, compile check clean.

**Not checked:** the game menu in a window (rendering needs the user's permission); a real power cut during the swap (the crash cases are simulated by leaving the files a crash would leave).

**CI** on `phase-10` (`829bd52`): 304/304, clean launch, save smoke OK. Phase 10 **approved** by the user and merged into `main`. Next in the build order: Phase 12 (exploration and equipment).

## 2026-12-06 — Immersion update ordered before Phase 12; QOL-G script for the current build

**Decision (the user's):** Phase 13, now the Immersion update (13A-13G: art direction, terrain, buildings, lighting and weather, game UI, audio and feel, performance and playtest), comes before Phase 12. This reverses the 2026-12-06 build order, which put exploration before polish. Reason: the core loop passed the Phase 7 gate, and art debt grows with every piece of content added. Spec 18 and ROADMAP.md updated. The update changes presentation only: no layout, balance or simulation changes (gameplay layout freeze, see the brief in 13A's entry).

**Step 0 state:** Phase 10 was already pushed, green (304/304) and merged with approval. The fuel endurance bug is fixed on its own branch (`fix-fuel-endurance`, FB-18). The Phase 7 gate's per-tester results are still missing; the user will send them later.

**QOL-G:** the user runs it now on the current build, in parallel with 13A. `docs/PLAYTEST.md` now covers survivors, workers, fishing, the storage panel, objectives, tips and the save menu (about 25 minutes, so the first worker and the fishing station are reached), lists the controls for the facilitator only, records milestone times, where players got stuck and their words, and asks nine questions (storage, fuel, buildings, objectives, gathering, UI, Cold Surge, atmosphere, voluntary play) that 13G asks again and compares.

## 2026-12-06 — Phase 13A: art direction and asset strategy

**Context:** the Immersion update (13A-13G) now comes before Phase 12 (the user's decision). Step 0 is recorded in the previous entry; its measurements are here.

**Step 0, performance baseline (pre-Immersion):** `tools/perf_probe.tscn` now also reports frame time p95/p99 and the sim tick while rendering, and has a `--scenario=workers50` (the 50-worker stress setup). Windowed at 1920x1080 (the window came out 1920x1071), Mobile renderer, vsync off, on the development PC (GTX 1660 Super; **not** Iris Xe class, which the spec budget names and which has not been measured):

| Scenario | mean fps | frame mean / p95 / p99 | draw calls | primitives | sim tick mean / p99 |
|---|---|---|---|---|---|
| Region 1 fully built, Cold Surge | 413.6 | 2.42 / 2.78 / 3.17 ms | 336 | 73,889 | 0.345 / 0.499 ms (surge) |
| 50 workers | 152.5 | 6.56 / 7.61 / 7.97 ms | 461 | 636,021 | 0.319 / 0.641 ms |

**Both are already over budget before any Immersion work:** draw calls above 300 in both, and 50 workers 4x over 150k triangles (characters, about 7-9k triangles each plus the shadow pass). Not traded away: 13G must solve it (character LOD/impostors, merged building meshes), and the per-category budgets in docs/ART_DIRECTION.md leave room for it.

**Step 0, Git LFS:** 41 + 33 tracked binary files, 8.7 MB per checkout with this phase. About 100 CI runs in the last month = under 1 GB of the 10 GiB monthly free bandwidth (GitHub docs: 10 GiB storage, 10 GiB bandwidth for personal accounts). The account's real usage cannot be read with the CLI token (needs the `user` scope); the user can check github.com/settings/billing. Not at risk now. Proposal for when 13B-13C add assets (above about 50 MB): cache LFS objects in CI (`actions/cache` keyed on a hash of `git lfs ls-files -l`, then `git lfs pull`) instead of `lfs: true` on every checkout.

**Step 0, game menu in a window:** `tools/ui_preview.tscn` now also renders the Esc game menu (opened only, never saved, so the real save slots are untouched) at 1280x800 and 1920x1080: slots, autosave line and buttons fit; no clipping.

**Asset research (with the user's standing permission to download CC0 packs):** seven free KayKit packs downloaded outside the repo and evaluated; Kenney's site hands out download links only to its own page session, so Kenney and Quaternius were listed, not downloaded (style differs from KayKit anyway). Table with licences, sizes, measured costs and a recommendation per category, including kitbash proposals and commission briefs for the fishing station, pipes and geothermal machinery: `docs/ASSET_CANDIDATES.md`. Committed (through LFS): only the 37 models and 4 atlases the showcase uses, 1.2 MB, in `assets/environment/kaykit/` (ASSETS.md). Nothing purchased.

**Built:**
- `docs/ART_DIRECTION.md`: reference board (no images yet; built on 5B and the characters), camera reality (measured 50 px/m at 1280x800), palette with hex values (wilderness, settlement warmth, ground states, danger, UI), scale table, rules (environment, buildings, materials, textures, snow, lighting), harvestable vs decorative, UI and icons, animation, per-category budgets.
- `presentation/art/kaykit_winter.gdshader`: one material for every KayKit environment model. Grades the pack atlas to the winter palette, recolours pines to teal, lays snow on upward faces with noise breakup, melts it on thawed ground up to about 1.6 m (roofs and pine tops keep theirs), optional glow for lantern glass.
- `tools/art_showcase.tscn`: the campsite slice rebuilt with the proposed art on the frozen gameplay layout (same tree, rock and bush positions as `World`, replayed from its seed; depot, campfire and shelter at their plot positions), a fixed thawed circle on the existing thaw shader (palette uniforms only), snowdrifts, clustered decoration with clearings, thawed grass only inside the circle, a kitbashed campfire with flame, smoke and flicker, a cottage shelter with roof snow, lantern and chimney smoke, a storage area (pallet, log stack, crates, barrels, sacks, canopy), the player and a chopping lumberjack (the existing CharacterVisual). Not referenced by the game. `-- --capture` renders 1280x800 and 1920x1080 in clear and heavy snow and measures each budget category by hiding it.
- `tools/art_compare.tscn`: the same four frames of the real game (campfire and shelter built, ground thawed, HUD hidden) at the same framing; side-by-side images in `.godot/art_qa/compare_*.png`.
- The main scene's Environment moved unchanged into `presentation/environment/frostline_environment.tres` so the showcase uses the same resource (WeatherPresentation still works on a duplicate).

**Measured (showcase, 1920x1080, clear, shadows included):** 159 draw calls, 76.2k primitives (heavy snow: 163 / 86.2k). Buildings 56 / 26.0k (separate props; 13C merges them per building), gather nodes 50 / 15.9k, decoration 42 / 14.1k (MultiMesh), characters 4 / 19.5k (two figures), terrain 4 / 0.6k, VFX 3 / 0.2k. The current game at the same view: 155 / 49.5k. Within the proposed budgets (250 / 145k).

**Findings:**
- KayKit Forest's free tier has no conifers; the Halloween Bits pines (318 triangles) recoloured are the pines. Forest `Rock_1/2` read as stacks and cubes at gameplay distance; `Rock_3` are the rounded boulders.
- **CPUParticles3D per-particle colours (color_ramp) render dark here** (Mobile renderer, Godot 4.7.2): smoke appeared as black discs until the tint moved to the material colour and the fade to the size curve. `BreathPuffs` (Character C) uses the same vertex-colour path; check its frames again in 13D.
- The existing thaw shader's frost-line edge shows a stair-step pattern up close on the development PC but not in the CI (lavapipe) frames; check on other GPUs in 13B.
- Iterations are in the frames: the first pass (box drifts, pink pines, roofs melted by the thaw, black smoke) was worse than the current game; fixed before review.

**CI rendering spike (branch `ci-render-spike`):** `.github/workflows/render-spike.yml`, manual (`workflow_dispatch`) plus pushes to that branch only; the normal CI workflow is unchanged. Ubuntu 24.04, xvfb, Mesa lavapipe (`mesa-vulkan-drivers`): Godot reports "Vulkan 1.4.318 - Forward Mobile - llvmpipe", so the project's own Mobile renderer, no renderer switch. The showcase capture ran in 77 s and uploaded the four frames as the `showcase-frames` artifact (2 MB, run 47666097397); the 1280x800 frame matches the local render. **It works**: later subphases can take screenshots in CI. Limits: software rendering, so no performance numbers from CI; a manual workflow only appears in the Actions tab once the file is on `main` (until then the branch push trigger runs it).

**Main game unchanged:** balance report byte-identical on `main` and `phase-13a` (`tools/balance_report.tscn`); the only game file touched is main.tscn (environment now an external resource, same values).

**Not verified:** Iris Xe class performance; motion (flame, smoke, chopping) only as stills, no movie clips yet; the hot spring, relays, frozen survivors and the lake edge are not in the showcase; nothing of the new look in the playable game (by design until approval).

**CI** on `phase-13a` (`f31849e`): 304/304, clean launch, save smoke OK. Phase 13A **approved** by the user from the before/after frames and merged into `main`. The fuel fix (`fix-fuel-endurance`), the QOL-G script (`qol-g-script`) and the render spike (`ci-render-spike`) are separate branches still waiting for approval. Next: 13B (terrain and natural environment, campsite slice) once the user confirms or adjusts its brief.

**Merged with the user's approval (2026-12-06):** `fix-fuel-endurance` (FB-18, CI 306/306), `qol-g-script` (QOL-G script, Immersion before Phase 12 in spec 18 and ROADMAP.md) and `ci-render-spike` (the manual render workflow; normal CI unchanged).

## 2026-12-06 — Start menu (before the QOL-G playtest)

**Why:** the user asked for a start menu before the big gameplay test (the game started straight into play). Its own branch, `start-menu`, outside Phase 13. It changes the first screen testers see; the QOL-G baseline is otherwise the same build.

**Built:** `StartMenu` (`game/ui/start_menu.gd`, last node of main.tscn): title, tagline, New game (focused, so Enter / pad A starts), Continue (the newest save that passes `SaveFormat` validation against this level, loaded through the normal `SaveGame.load_slot` path; disabled with "No save yet" otherwise; a failed load stays on the title and says why), Quit. Frostline theme. While it is open the level is paused (`SceneTree.paused`, the menu runs with `PROCESS_MODE_ALWAYS`), the HUD is hidden and autosave is off, so opening and closing the game without playing never overwrites the autosave. Shown once per launch (a loaded save reloads the level without the title) and only when main.tscn is the launched main scene in a window: tests, tools and headless runs never see it.

**Tests:** `test_start_menu.gd` (3: not shown in tests or tools and the simulation runs; opening pauses the level, hides the HUD, Continue only with a valid save; New game resumes; Continue without a save does nothing). `test_hud_layout.gd`: the start menu fits 1280x800, 1422x800 and 1280x1024 with a long error message. Targeted: start menu 3/3, HUD layout 7/7, save/load 5/5 (one earlier local run had the 50 ms save-time check at 63 ms while the user's game was running; passed on two reruns and on `main`), tips 6/6. No save files written by the tests.

**Rendered (standing permission):** `tools/ui_preview.tscn` now also renders the start menu (1280x800, 1920x1080), and a Movie Maker recording of a real launch shows the title over the paused, dimmed level. The user's autosave was untouched.

## 2026-12-06 — Progression update P1-P6 ahead of 13B-13G

**Decision (the user's):** further independent playtests found two problems: input prompts show several devices' controls at once (FB-19), and players reach a point within about 10 minutes where nothing meaningful is left to do and no further resource areas are reachable (FB-20, critical). Both are fixed before heavy visual polish. New build order: ... 10, 13A (done), **P1-P6**, 13B-13G, 12 (remainder), 11, Region 1 completion (final polish), external demo, 15, 14. Spec 18 has the P1-P6 briefs with acceptance criteria.

**Reconciled so nothing is built twice:**
- P1 takes 13E's HUD target (one objective with the next action, one prompt, one home per piece of information, tips with input glyphs). 13E keeps the backpack slot grid, the settlement overview, UI scale and the settings file. Touch prompts stay a hook until Phase 14.
- P3 takes Phase 12's Region 1 territory and abandoned structures and most of Region 1 completion. P5 takes Phase 12's workshop and first equipment line. Phase 12 keeps territory beyond Region 1, region-specific conditions, advanced tools, vehicles and further tech. Region 1 completion becomes the final polish pass.
- 13B-13G run after P6 on the expanded Region 1, so terrain, buildings and lighting are done once (13A's "campsite slice first" no longer needs a second pass). New P3 landmarks follow docs/ART_DIRECTION.md where assets exist.
- 13A's gameplay layout freeze does not hold for P3: the expansion is an intended layout and balance change (balance report and physics playthrough rerun and recorded, ids kept where practical, otherwise a save version bump with a tested migration).
- P2 and P6 build on the Phase 9 headless economy simulation (archetypes, step 2 measurements); P6 adds the progression-bottleneck warning.
- Known gates to check in P2: outposts and the fishing station open only after the first Cold Surge (`requires_surges = 1`, first surge ends at 13:00).

**Next:** P1 after the user's go-ahead. P2 only reads and measures (no game changes), so it could also run before or alongside P1 if the user prefers the diagnosis first.

## 2026-12-06 — P1: input prompt simplification and the minimal HUD

**Built:**
- `InputPrompts` (`game/ui/input_prompts.gd`, a node in main.tscn plus static functions): the active device (keyboard and mouse, gamepad; touch is a hook for Phase 14) switches on real input only (stick or trigger past 0.5, mouse movement of 4 px or more, presses; releases, drift and jitter never switch). For each action it shows the first binding of that device from the InputMap, so changed bindings show as they are; an action with no binding on the device (heat overlay on a pad) shows no prompt at all rather than another device's key. Glyphs: Kenney Input Prompts (CC0, downloaded from Kenney's itch.io page with the standing CC0 permission), filled keyboard and mouse and Xbox Series SVGs; keyboard and mouse glyphs tinted amber so they read on snow; a key without a glyph shows as text in brackets.
- Every input hint uses it: the interaction prompt (now a verb, "Build Campfire", plus hold or press; the HUD adds the glyph: "Hold [E] Build Campfire" / "Hold [A] Build Campfire"; notes such as "Campfire needs wood" have no key), the chop hint above the target (a billboard glyph over "Hold to chop"), the objective's next action, the tips (one short sentence, one action glyph, "[X] Got it"), the objective's show-glyph, the storage panel hint (mouse: click and Shift-click; pad: A moves the chosen amount). Strings no longer name keys anywhere ("E / (A)", "LMB / Space / RT", "(Tab)", "O: show", "X: got it" are gone).
- Minimal HUD (13E's target, moved here): top bar with wood, stone, food and heat used/capacity, weather on the right (settlers moved to the Tab panel, the backpack to its own corner); the objective is a short title with compact progress ("Build the shelter 0/40"), open conditions, and one next action ("Next: Gather 26 wood", "Next: Hold [E] at the plot"); alerts are shorter ("Backpack full", "COLD SURGE in 3:00 - store 20 wood"); the prompt sits in a dark pill at the bottom centre; bottom right shows the tool last used and the backpack load. One home per fact: per-material delivered/total stays on the plot, the focused plot's card shows only what is still needed and where it can come from (carrying, storage), the objective only what to do next. Objective titles lost their descriptions ("Build the shelter" instead of "... - beds and a warm place to wake up"); settler labels lost their instructions.

**Tests:** new `test_input_prompts.gd` (4: device switching without drift or jitter; one binding per action per device, no prompt for an unbound action; custom bindings; HUD prompt, objective and tip never show the other device's glyphs). Updated: `test_intentional_interaction.gd` (verb, hold, "Hold E/A Build Campfire"), `test_objectives_and_tips.gd` (compact objective, the card's breakdown), `test_hud_layout.gd` (top bar without backpack or settlers, the backpack corner bottom right). Targeted runs: input prompts 4/4, objectives and tips 6/6, HUD layout 7/7, interaction 7/7, settlers 6/6, Cold Surge 15/15, weather presentation 6/6, storage 10/10, interaction bugs 5/5, construction 29/29, heat 26/26.

**Rendered (standing permission):** `tools/ui_preview.tscn` now also captures the HUD at the depot for keyboard and for gamepad (`00_hud_*`): one device each, glyphs readable on snow, prompt pill, compact objective, corner.

**Local tooling note:** another session keeps a git worktree at `.claude/worktrees/audio-13f`, inside this folder; Godot imported it as part of the project and the compile check failed on duplicate classes. `tools/compile_check.gd` now skips `res://.claude`; locally an untracked `.claude/.gdignore` keeps Godot from importing it (not committed; CI is unaffected).

**Not verified:** a real gamepad in the hands of a player (device switching was tested with synthetic events); touch prompts (Phase 14).

**CI** on `p1-input-prompts`: 314/314, compile check clean, save smoke OK. P1 **approved** by the user and merged into `main`. Next: P2.

## 2026-12-06 — P2: progression dead ends investigated

**User instruction:** during P2 the user said to work through P2-P6 without stopping for approval; each phase is merged after green CI ("autonomous P1-P6").

**Built (tooling only, no game change):** the headless runner (`tools/headless_run.gd`) tracks every 10 s whether the player has a meaningful achievable objective (open plot, rescuable survivor, cache with loot), records each stretch without one as a bottleneck with its cause and length, records meaningful progress events and the gaps between them, and tree depletion near the camp (`summary.progression`; per-sample `options` in the CSV). New `--loot=1` option: the scripted player empties revealed caches (off by default, so the balance-check archetypes are unchanged; the playtest-calibrated pacing tests keep their numbers). Test: `test_headless_run.gd::test_progression_report_lists_options_and_bottlenecks`.

**Findings (60-minute runs, all seven scripted players; full report docs/PROGRESSION_REPORT.md):** every player builds all 14 plots, rescues all 3 survivors and empties all 4 caches by minute 17-25 (scripted, about 25-35 min for a person), then has nothing meaningful for the rest of the hour (68-82% of 60 minutes). Before that, everyone who plays efficiently waits 4-6 minutes for the first Cold Surge to end, because four plots (geothermal, both outposts, fishing station) open only after it; at human speed this wait starts around minute 9-10, which is the playtesters' report. Not resource exhaustion (at least 53 of 63 trees always stand, regrowth everywhere), not reachability, no softlock (0 deaths, 0 invariant violations). All content sits in about 35 x 27 m of the 90 x 90 m map. Diagnosis: insufficient content, then the timed gate, then guidance that points "beyond the frost line" at nothing.

**Plan for P3-P6** (in the report): replace the surge gate with territory and exploration gates (P4), connected areas with purposes across the whole map (P3), a workshop whose upgrades open those areas (P5), then re-run this report as the P6 measure.

**CI** on `p2-progression-investigation`: 315/315, save smoke OK. P2 merged at the user's instruction (autonomous P1-P6). Next: P3.

## 2026-12-06 — P3A: Region 1 layout, areas, landmarks, dependency design

**User:** approved the P2 diagnosis and direction (insufficient content and artificial gating are the main problems) and asked for P3-P6 with extra requirements (distinct purpose per area, no time gates, several progression paths, data-driven equipment, a regional conclusion), starting with P3A, and to keep working without stopping.

**Design:** docs/REGION1_DESIGN.md: six areas over the whole 90 x 90 m map (campsite, northern forest, frozen lake, logging outpost, research outpost, mountain pass), each with a landmark, a salvage site, survivors and a heat route; the dependency graph with no time gates; the four paths after the tutorial; the region's conclusion (Pass Waystation); equipment summary. ROADMAP splits P3 into P3A (this) and P3B (sawmill and planks, iron deposits, the Pass Waystation).

**Built (branch `p3-region-expansion`):**
- 10 ancient pines (northern forest, a few by the logging outpost), 6 trees for the outpost's workers, 6 mineral deposits at the pass; spawned after every older id (older saves keep their ids; tested by stripping all P3 ids from a save and loading it).
- Salvage sites: caches on the surface (`BuriedCacheDef.on_surface`), searchable from the start from 3.2 m (`Balance.salvage_reach`), each with a find (`finds`: five blueprints and the geothermal regulator; `ThawDiscoveries.found`, saved, validated). Searching grants the find even when nothing of the supplies fits (playtest: "Hunter's Hut - search it, I can't do anything there": the crate stood 2.5-4.5 m from the hut and reach was 2 m; crates now stand at each structure's front).
- Five landmarks (KayKit models under the 13A winter material, `presentation/vfx/landmarks.gd` with the shared `KayKit` helper; no collision, no ids).
- Six new survivors, 10 relay plots, the restorable Logging Outpost (2 lumberjacks, 2 beds) and a Bunkhouse (4 beds). An area's route opens once its salvage site has been searched (`ConstructionSite.requires_find`); the objective names the reason ("Opens after: search the Hunter's Hut").
- Deep cold at the research outpost (`PlayerSurvival.register_cold_zone`, `ColdZone` node; exposure x3; HUD "Deep cold").
- Playtest request: the storage panel's backpack column is now on the left, the settlement's storage on the right.

**Scripted players:** follow the objective's main chain first (the 14 pre-P3 plots), build area plots from the Cold Surge step on, prefer ordinary trees and rocks to ancient pines and deposits, and never search salvage unless asked to explore (`InteractionComponent.takes_salvage`, `--loot=1`). Found by comparing runs event by event: the deterministic bots walked past the sled while foraging, searched and looted it (they hold interact all the time), which delayed the first rescue by 40 s; and an open south-east relay kept the round-trip bot's wood for itself. The balance checks are inside every spec window again; the physics playthrough builds all 14 campsite plots (1071 s).

**Known, not P3:** the physics bot's stone round trips stall (2.1/min here, 1.8/min on `main` in the last CI run): a pre-existing bot pathing issue; the test asserts only that stone arrives.

**Tests:** new `test_region_expansion.gd` (7: older ids unchanged; salvage searchable from the start, finds granted once; searching from the hut with storage full; a pre-P3 save validates and loads; deep cold x3; a relay chain thaws the northern survivor once there is heat for it; ancient pines hold more but take longer). Targeted: region 7/7, balance checks 5/5, campsite playthrough 3/3, headless run 6/6, interaction 7/7, interaction bugs 5/5, storage 10/10, objectives and tips 6/6, save/load 5/5.

## 2026-12-06 — P3B: planks, iron, the Pass Waystation

**Built:** the Logging Outpost is a restored sawmill: while its lumberjacks are WORKING it turns stored wood into planks (2:1, 3 a minute per worker; `sim/economy/processing.gd`, its own flow category, never the fire's reserve). Six iron deposits at the pass (worn pickaxe works, slowly). The Pass Waystation (16 planks, 10 iron, 20 stone, after the third west relay) concludes Region 1: a long toast and the objective say the region is reclaimed and that this is all the current content. Planks and iron appear in the storage panel and top bar only once the settlement has any (`GameMenus.known`).

**CI** on `p3-region-expansion`: the first run failed one stale assertion (the tutorial step list now ends with `reclaim_pass`); fixed. P3 merged at the user's instruction (autonomous P1-P6) after green CI.

## 2026-12-06 — P4: no time gates, concurrent goals

**Built (branch `p4-continuous-progression`):**
- Removed every `requires_surges` gate (outposts, fishing station, geothermal station). The geothermal station now needs the storage expansion and the geothermal regulator found at the Research Station (deep cold). Cold Surges stay events (10:00, then every 20 minutes); nothing waits for them.
- `Goals` (`game/ui/goals.gd`): after the tutorial chain (up to the storage expansion) the objective shows one goal out of everything open: the Cold Surge while announced or on, settlement (free survivors, beds), economy (open plots), exploration (unsearched salvage), equipment (P5), the region's conclusion. One is recommended by a fixed category priority and kept until it is done (a surge goal pre-empts it); distance never switches it. Tab lists all open goals in a second column; pressing one tracks it, pressing it again returns to the recommendation. The objective marker points at the tracked goal's target.
- Scripted players explore once the tutorial chain is done: open plots first, the regulator before other ruins.

**Measured (seed 7):** the efficient player builds the storage expansion at 560 s, prepares for and survives the surge (600-780 s), fetches the regulator and builds the geothermal station at 890 s, inside the spec window (600-900 s) without the clock gate: the surge is not trivialized, because preparing for it comes first. The player who ignores the warning recovers in 61 s. The physics playthrough fetches the regulator and builds all 14 campsite plots.

**Fixture fix:** the round-trip fixture's player no longer searches ruins while holding interact (it kept stopping at the Hunter's Hut).

**CI** on `p4-continuous-progression`: the first run failed two tests: the heat plot-order test still waited for a Cold Surge before the geothermal station (now: found regulator), and the Tab panel's goal list assigned an untyped empty array to `Array[Dictionary]` before open play. Both fixed; the second run is green. P4 merged at the user's instruction (autonomous P1-P6).

## 2026-12-07 — P5: workshop and first equipment line

**Built (branch `p5-workshop-equipment`):** the Workshop plot (20 wood, 12 stone) opens after the geothermal station; interact at the finished workshop opens its panel. `Equipment` (`sim/progression/equipment.gd`, data in `data/equipment/`) makes six upgrades once each from spare stored materials after their blueprint is found: larger backpack, reinforced axe, reinforced pickaxe, insulated clothing, portable heater, transport sled. Effects apply in one place (tools, backpack capacity, clothing, heater exposure, the player's movement only). Saved and validated (`equipment` section). Shown on the figure (`EquipmentVisual`, `ToolVisual`). Equipment goals join the goal list.

**Found while testing:** opening the workshop with the storage expansion let it take the stone the geothermal station needed (efficient player's station 890 s -> 953 s, past the spec window); it now opens after the station. The round-trip fixture's always-holding bot stalls at the open workshop plot; the fixture builds it by command.

**Merged** to `main` at the user's request for a playtest before the P5 CI run and the long economy evaluation finished.

## 2026-12-07 — P6: progression balance

**Measured:** all seven scripted players ran 60 minutes (seed 7) on the full Region 1. Results are in the P6 section of docs/PROGRESSION_REPORT.md:
- every player reclaims the pass, at 36:44-46:38 (efficient 42:17, about 59 minutes for a person)
- all six upgrades and nine settlers
- 0% of the time without an objective before the conclusion
- no forced waiting over 2 minutes

No costs raised.

**Fixed:** the sawmill made 0.5 planks a minute per worker, not 3. `Processing.rate_per_minute` summed worker productivity, which includes the 0.16 base. The data rate is per normal worker, so it now divides by the base. This alone had the waystation waiting about 16 minutes for planks.

**Headless runner:**
- Scripted players explore at the last tutorial step (`reclaim_pass`), build the workshop right after the geothermal station, and gather what an upgrade lacks (planks from storage).
- They deliver what they carry to the plot that needs it, count only whole units of room, and skip ruins whose contents have nowhere to go.
- They drop a load that neither storage nor any plot takes, and deliver a load that finishes a plot before foraging.
- The report has `region_complete_s` and a "forced waiting" warning for any stretch over 2 minutes without an objective before the conclusion.

**Decision:** the slower player concludes at about 65 minutes for a person, just past the 60-minute target. That is acceptable for a first-time player; the human playtest decides whether to shorten the late iron and plank needs.

**CI** on `p6-progression-balance`: green on the first run. P6 merged at the user's instruction (autonomous P1-P6).

## 2026-12-08 — 13B: terrain

**Brief** confirmed by the user, from my draft:
- a snow relief you only see, with flat collision
- hills beyond the walls
- decoration, drifts and area identity across Region 1
- thawed grass along the frost line
- the frost-line edge fix
- the budget

**Built (branch `phase-13b`):** `Terrain` (`presentation/environment/terrain.gd`, a node after Landmarks in main.tscn) does five things:
- builds the ground as 25 chunks of 32 m with 1 m quads over ±80 m
- holds the relief at zero within reach of every usable thing, from the gameplay groups, landmarks, roads, lake and spawn clearing
- raises hills beyond the walls, capped on the camera's side by the line of sight
- places decoration as MultiMeshes, 13A rules per area
- rebuilds thawed grass when the thawed circles change

`presentation/art/thaw.gdshaderinc` is shared by the ground and KayKit shaders. With it the relief melts flat where the ground thaws, decoration on the relief sinks with it (per-instance height), and the KayKit props' snow follows the same circles in the game. Before, only the showcase fed them. `KayKit` gained the showcase's decoration variants, `set_zones` and `mesh_of`.

**Frost-line edge:** the stair-step seen in 13A came from the glints. They were square cells with a sin() hash. They are now small round sparkles, with a sin-free hash for all thaw noise. The close-up frame shows a smooth edge.

**Measured** with `tools/terrain_preview.tscn`: 11 views, 1280x800, clear weather, three announced bounded runs.
- Terrain plus decoration: 31-40 draw calls and 14-29k primitives per view; whole frames 72-190 draw calls, 36-90k primitives.
- Splitting the beyond-wall pines per side made it worse (+25 draw calls), because the shadow pass draws them all anyway. They now cast no shadow instead.
- Terrain builds in about 0.36 s at level load (headless).

**Tests:** new `test_terrain.gd`, 6 tests:
- no collision and no gameplay role
- flat on everything usable and on the road
- relief low but present
- nothing beyond the camera-side walls above the line of sight, decoration included
- decoration at least 0.9 m from usable things
- grass only on thawed ground, thickest at the edge

Full suite 345/345 locally.

**CI** on `phase-13b`: green on the first run. 13B **approved** by the user from the six frames and merged into `main` (2026-12-13).

## 2026-12-06 — Audio: CC0 sound effects and soundtrack (early 13F slice)

**Why:** the user asked for real sound effects and music, all free to use, worked on its own branch (`audio-13f`, a separate worktree) while another session works on `progression-roadmap`. Presentation only: no simulation, balance or layout change.

**Sources:** everything CC0, downloaded from OpenGameArt (Kenney's own site gives download links only to its page session, as in 13A): Kenney RPG Audio and Music Jingles, qubodup Impact and dry snow steps, six music tracks. Full register with authors and links in ASSETS.md. Short SFX converted to mono 44.1 kHz WAV (spec: `.wav` for SFX, `.ogg` for music) and levelled to about -20 dB mean (peak at most -1 dB); music re-encoded to Vorbis q5 at the same loudness (the originals differed by 20 dB). Total 1.3 MB SFX + 8 MB music, through LFS.

**Built:**
- Variant sets are Godot's own `AudioStreamRandomizer` resources (`assets/audio/sfx/*.tres`: axe, cloth, creak, place, pickup, snow_step), no new code for variation.
- `HarvestFeedback`: axe = chop/wood impact, pickaxe = stone impact, rod = cloth, crack/thud/smash = the impacts pitched. Well-timed hits play the same sound 15 % higher (the procedural set had a second sound).
- `Feedback`: forage = cloth rustle, pickup = leather handling, deposit = wooden placing, delivery = wood impact, plot opened = door, cancel = latch, completion and discovery = pizzicato jingles; player footsteps in snow every 1.4 m walked on their own voice (-9 dB). Death, heartbeat, cold warning, surge cues and wind stay procedural (no fitting recording yet).
- `Music` (`presentation/audio/music.gd`, after WeatherAudio in main.tscn): four calm tracks in turn with 45-120 s quiet gaps (first after 4 s, so it also plays over the start menu); a Cold Surge warning fades to "A Blizzard For Two", then "Insistent" repeats until the surge ends; a save loaded during a surge resumes the surge music. Like the wind, nothing starts with the Dummy audio driver (the CI leak race); `track` still follows, so tests read it. Removed by the headless runner, perf probe and art compare like the other sound nodes.

**Tests:** `test_music.gd` (2): calm track after the opening gap; warning, surge, end switch the tracks.

**Not verified:** nothing was listened to (no window, no audio here): mix levels, whether the chosen recordings fit (especially the jingles and the surge pieces), footstep rhythm against the gait, and whether `calm_track`'s loop seam is clean. Needs a listening pass by the user. Skipped: volume settings / audio buses, fire crackle and worker sounds, footsteps for workers.

**Merged (2026-12-13)** into `main` at the user's request, from `audio-13f` (built on main from before P1-P6) through `merge-13f-audio`. Conflicts were only in ASSETS.md and this log; both sides were kept. The Music node joins `HeadlessRun.SOUND_NODES`, so the later tools that remove sound nodes (including `terrain_preview`) leave it out too. The listening pass is still open.

**CI** on `merge-13f-audio`: the first run failed in the save smoke step. A snow footstep was still playing at quit, because loading moves the player and that counted as walking. Footsteps now skip teleports (over 4 m) and, like the wind and music, never start without an audio device. The second run is green; merged.
