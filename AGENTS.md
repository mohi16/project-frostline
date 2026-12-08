# AGENTS.md

Read this before changing anything. The spec ([PROJECT_FROSTLINE_SPEC.md](PROJECT_FROSTLINE_SPEC.md)) wins on any conflict.

## Pinned toolchain

- Godot **4.7.2 stable**, standard build (`4.7.2.stable.official.ed1daf0bf`). Never beta/RC/dev. Upgrade only at a phase boundary on a branch.
- GUT **9.7.1** in `addons/gut/`.
- GDScript only, statically typed. `untyped_declaration` is an **error**. No C#.

## Layers (spec 16)

| Folder | Layer | May depend on |
|---|---|---|
| `data/` | Definitions and balance (`.tres`), read-only at runtime | nothing |
| `sim/` | Plain `RefCounted` simulation, deterministic | data |
| `game/` | Nodes: player, world, buildings, input, the `Sim` autoload | data, sim |
| `presentation/` | Visuals, camera, HUD, audio; never changes state | everything, read-only |

- `sim/` never extends `Node`, calls `get_tree()`, uses `Input`, rendering/physics servers, `.tscn` files or `res://game/` / `res://presentation/` paths. `tests/test_architecture.gd` enforces this.
- One autoload only: `Sim` (`game/core/sim.gd`). It owns the `Simulation` and runs the fixed tick (rate in `data/balance/default_balance.tres`).
- Commands in, state changes inside the sim, signals out.
- All balance values in `data/`. Other fixed values are named constants.
- Resource amounts: integer milli-units. Entity IDs: strings. Saves: JSON only, never `load()` a player file.
- Every stateful sim system has `to_save_data()` / `load_save_data()`.

## Player interactions (game/player/interaction_component.gd)

QOL-B: walking never spends resources. One highlighted focus (priority rescue > deliver > pack/cache > storage > plot info > inspect, then distance weighted by facing) and a prompt; the interact input (E / pad A) runs it: hold to deliver / use storage / take, press to rescue / inspect. A held interaction is locked to its target; when it ends, `awaiting_release` stays set until the input is released. Automatic: cancel (hold C), collect drops on the ground, forage (paused while the tool is in use). QOL-C: E at storage opens the storage panel (`game/ui/game_menus.gd`, also the Tab inventory panel); its buttons call `StorageCommands` (`game/player/storage_commands.gd`: deposit, withdraw (fuel reserve only on purpose), deposit_all, drop via `Harvesting.drop_from`), which go through the ledger; refusals come with a reason. QOL-H: the storage panel is two columns of resource cards (click moves the shared 1 / 5 / All amount across, Shift-click all, drag onto the other column); the fuel reserve override appears only after a refused attempt; menus are styled by the reusable `assets/ui/frostline_theme.tres` (use its type variations, never unstyled widgets). Scripted players set `storage_opens_panel = false` and hold interact for the quick step. Scripted players call `InteractionComponent.step(delta, interact_held, interact_pressed, cancel_held)`; scene tests add `tests/helpers/auto_interact.gd`. Never pick up what has nowhere to go (see ECONOMY.md).

## Harvesting (sim/economy/harvesting.gd, game/player/harvest_component.gd)

Trees and rocks only yield through `Harvesting.strike` (tool, cooldown, damage) and their pieces become ground drops (ledger inventories) that `collect` moves into an inventory. Never award resources from animations or tweens. `HarvestComponent.step(delta, held, just_pressed)` is the one entry for tool input; scripted players and future workers call it (or the sim commands) with the same rules.

## Survival (sim/survival/player_survival.gd)

The game (`game/player/exposure_sensor.gd`) decides the player's zone from heat sources and shelters and reports it with the position each physics frame. The sim applies warmth/health per tick, resolves death (drops the pack, records the loss), then emits `died`; the player node only moves the body.

## Input prompts (P1: game/ui/input_prompts.gd)

Every on-screen input hint goes through `InputPrompts`: `line(action, verb, hold)` (rich text with the glyph), `glyph(action)`, `plain()` (Label3D, tests), `texture()` (world sprites). One binding per action, for the active device only (`InputPrompts.device`, switched by the `InputPrompts` node in main.tscn on real input; stick drift and mouse jitter below thresholds do not switch), read from the InputMap. Never write key names into strings ("E", "LMB / Space / RT"). An action without a binding on the device shows no prompt. Glyphs: Kenney Input Prompts (`assets/input/`). The interaction prompt is `prompt_verb` + `prompt_hold` (the HUD adds the glyph) or a note in `prompt`.

## HUD refresh

Ledger and construction signals only mark the HUD dirty; it rebuilds once per frame. Never do presentation work synchronously in a simulation signal handler: it runs inside the tick (9B: it made the tick 4x slower with 50 settlers).

## HUD and labels (QOL-D)

Permanent HUD (P1): top bar (wood, stone, food in storage, heat used/capacity, weather on the right), objective (title, compact progress, conditions, one next action), alerts only while they apply, warmth/health bottom left, one bottom-centre column (toast, warning, inspect, the focused plot's card, the prompt pill), backpack load and tool bottom right. One home per fact: the objective says what to do next, the plot shows its delivered/total, the focused plot's card the breakdown. Details go in the H panel (`ViewOptions.heat_overlay`, game/ui/view_options.gd), which also shows the fires' circles and `presentation/vfx/heat_overlay.gd`. Everything is anchored/contained and wraps; `tests/game/test_hud_layout.gd` checks the logical sizes 1280x800, 1422x800, 1280x1024 for clipping and overlap. World text only near the player (`NearLabel.player_within`): plot names 14 m, rows 5 m or focus, frozen 20 m, survivors and caches 8 m, workers 10 m.

## Settlers and buildings (QOL-E)

`Workforce.assign(settler, site)` / `unassign(settler)` (reasons as constants; unassign moves the load to storage and keeps the settler idle until assigned; saved as `kept_idle`). The Tab panel's settlers list uses them (`GameMenus.settler_line`). `Population.settler_name` names settlers by join order. Idle settler figures stand by the shelter with a reason label. `presentation/vfx/building_identity.gd` adds placeholder silhouettes to each building's final stage.

## Readability (Phase 8D)

Icons live in `assets/icons/` (original SVG) and are read through `Icons` (`game/core/icons.gd`): `texture()` for 3D sprites, `bbcode()` for rich-text HUD lines. Plot rows are built by `ConstructionSite` (`Needs/Need_<resource>`, `Needs/Need_heat`, `Needs/Hint`). Objectives come from `Tutorial.STEPS` (sim, derived from state); `Objectives` (`game/ui/objectives.gd`) turns the step into a title, sub-objectives with quantities, the next priority and its place, which `ObjectiveMarker` (presentation) highlights (O) and points to off screen. QOL-F: `Tips` (`game/ui/tips.gd`) shows one contextual tip at a time, once, closed by doing it or X; tests reading a fresh game should expect the first tip.

## Goals (P4: game/ui/goals.gd)

No plot waits for a Cold Surge (`requires_surges` stays for later regions; Region 1 uses none). After the tutorial chain (to the storage expansion) `Goals.available` lists every open goal (surge, settlement, economy, exploration, equipment, region), each pointing at real content; `Goals.current` is the tracked goal, else the recommendation (category priority, kept until done, never by distance). Tab lists them; pressing one calls `Goals.track`.

## Equipment (P5: sim/progression/equipment.gd, data/equipment/)

`Equipment.make(id)` (blueprint found, workshop built, materials spare in storage) spends through the ledger and applies effects in one place: tools via `HarvestComponent.tool_for` -> `Equipment.tool_for`, backpack via `ResourceLedger.set_total_capacity`, clothing via `PlayerSurvival.equip`, the heater via `PlayerSurvival.equipment_exposure` (burns backpack wood each tick), the sled via `Simulation.player_movement_multiplier` (the player only; workers use `movement_multiplier`). The workshop panel (`WorkshopUi`, opened by interact at the finished workshop) only calls `make`. `EquipmentVisual` and `ToolVisual` show owned upgrades on the figure.

## Population (sim/population/population.gd)

Survivors register with `Population` (positions become `ThawDiscoveries` points). `rescue_blocker` / `rescue` decide joining (bed, food); `tick` eats from storage; workers read `food_efficiency()` and `is_starving()`. Eating is ledger consumption from storage of `Population.FOOD` and the `eating` flow, never heating.

## Workers (sim/population/workforce.gd, game/workers/)

`Workforce` assigns idle settlers to free `BuildingDef.worker_slots` (join order, building id order), decides the state (idle / working / starving / no_heat: exactly 0 output) and `productivity()` = base x clamped modifiers. Workers carry in ledger inventories `Workforce.inventory_for(settler)`. The `TaskScheduler` node spawns one `Worker` per employed settler and hands out tree claims; a `Worker` produces only through `Harvesting.strike` / `collect` at its productivity, collects only drops it felled (`Harvesting.get_drop_actor`), and unloads into storage, like the player. `PathPlanner` routes around standing trees and rocks. Headless runs set `TaskScheduler.manual_step` and call `step()`. Workers report their position (`Workforce.report_position`); during a Cold Surge one on frozen ground is `SHELTERING` until it ends, and only thawed nodes are claimed. Weather's outdoor productivity reaches workers only through `Simulation._apply_weather` (`Workforce.weather_multiplier`). A stopped worker carries its load to storage before it stands still. Idle workers look for work once a second (staggered), and search drops only after their own strikes dropped pieces; `tests/game/test_worker_stress.gd` guards 50 workers (tick < 2 ms, worker step < 4 ms).

## Heat (sim/heat/heat_network.gd)

Plots register their position with the network; it recomputes zones, allocation and fuel every tick. Read it through `is_point_heated`, `is_building_heated`, `is_source_lit`, `get_zones`, `demand/capacity/output/deficit`, `fuel_per_minute`. Never compute heat in the game layer.

## Frost line (sim/heat/heat_network.gd thaw, sim/frostline/thaw_discoveries.gd)

Thawed ground (`is_point_thawed`, `is_building_operating`) is what gameplay reads; allocation (`is_point_heated`, `is_building_heated`) drives fuel. Movement speed comes only from `Simulation.movement_multiplier` (the player: `player_movement_multiplier`, which adds equipment).

## Terrain (13B: presentation/environment/terrain.gd)

Presentation only; collision stays the flat ground box. The snow relief is zero within reach of every node in the groups of `Terrain.CLEARANCE`, and of the landmarks, roads, the lake and the spawn clearing. A new kind of usable object joins one of those groups, or gets a clearance there. The relief melts flat in the shader where the ground thaws (`presentation/art/thaw.gdshaderinc`, shared with the KayKit shader). Decoration goes through `Terrain._decor`, at least 0.9 m from anything usable. Beyond the camera-side walls (+x, +z) nothing rises above `LINE_OF_SIGHT` per metre beyond the wall. `tests/game/test_terrain.gd` checks all of this.

## Weather (sim/weather/weather.gd)

Seeded, fixed-tick weather states with transition rules from `data/weather/`. Only `Simulation._apply_weather()` applies weather to gameplay (survival exposure, heat demand, cached movement multiplier); never multiply by weather anywhere else. Movement still comes only from `Simulation.movement_multiplier`. Presentation reads weather definitions and must not change simulation state.

## Characters (docs/CHARACTER_BRIEF.md)

`CharacterVisual` (`presentation/character/character_visual.gd`) is the one figure for the player, workers, idle settlers and unrescued survivors: KayKit Rig_Medium (CC0, ASSETS.md), merged into one skinned surface per look with generated LODs, recoloured atlas per look (player ochre, workers by profession, survivors grey), idle animation that keeps playing while the body is frozen. It is a child of the body; colliders never change. Attachment points (BoneAttachment3D): `RightHand` (handslot.r), `LeftHand` (handslot.l), `Back` (chest), `Head` (head); later equipment and loads go there. Character B: an AnimationTree blends idle/walk/run by the figure's measured speed (`speed`, from its own movement over 0.1 s, never input) with gait playback = speed / authored ground speed (`playback_scale`, `WALK_GROUND_SPEED`, `RUN_GROUND_SPEED`, re-measured by `test_character_animation.gd`); drivers set `task` (looping clip; `task_phase` locks `STRIKES` clips to the strike cycle), `carrying`, `shiver`, `frozen`, `face_point` and fire `play_once`. Drivers: `PlayerAnimator` (presentation/character), `worker_visual.gd`, `settler_figures.gd` (rescue cheer), survivor spots (frozen until thawed). Death plays on a presentation-only copy (group `character_corpses`); respawn stays instant with a rise. Character C: loads are `LoadPieces` (one resource-shaped piece per 3 units), tools hang on the back via `stow()` while not in use (`ToolModels`), `BreathPuffs` at the mouth by `intensity_for(cold)`. Signal handlers only set flags. `tools/character_preview.tscn` and `tools/character_motion_preview.tscn` render the review frames into `.godot/character_qa/` (window: ask first).

## Persistence (Phase 10: sim/save/save_format.gd, game/core/save_game.gd)

A save is the envelope `SaveFormat.envelope(Simulation.to_save_data(), game data, time)`: versioned JSON, never a Resource. `SaveFormat.parse` limits size (10 MB) and checks format/version (migrations per version); `SaveFormat.validate(data, sim, balance)` checks every section (types, bounds, id format, every id registered by the world, drops match ledger stock, no duplicated settlers) before anything is restored. `SaveGame` writes fixed slots (`slot_1..3`, `autosave`) under `user://saves/` atomically (.tmp, read back, old file to .bak, rename) and reads the newest valid of save, complete .tmp, .bak. `SaveGame.load_slot` validates against the running world, then resets the Sim and reloads the level; `SaveLoader` (in main.tscn after every node that registers level data, before every node that reads state at start) applies it and emits `Sim.loaded` (plots and gather nodes redraw), then restores the player and tips. New stateful systems: add `to_save_data`/`load_save_data` and a section check in `SaveFormat.Check`; new nodes that register level data go before SaveLoader, readers after. `Autosave` saves every 3 minutes and on window close (off headless). Esc with no panel open shows the game menu (`GameMenus.open_system`). `StartMenu` (`game/ui/start_menu.gd`, last node of main.tscn) shows New game / Continue / Quit once per launch over the paused level (HUD hidden, autosave off), only when main.tscn is the launched main scene in a window; tests and tools never see it (they open it with `auto_open = false` + `open()`). `tools/save_smoke.tscn` (headless, also in CI) saves, changes and loads through the real level.

## Tools

- `tools/headless_sim.tscn` (`godot --headless --path . res://tools/headless_sim.tscn -- --policy=prepares|ignores_warning|casual|ignores_heating|stockpiles|automation_heavy|over_recruits --seconds=780`): headless economy simulation of the real level and rules, no window; writes JSON and CSV to `.godot/sim_reports/`, exits 1 on a broken invariant. The summary carries the spec 15 step 2 measurements (first survivor/worker, storage time at zero/full and average, heat/food shortage share, worker utilization) and `warnings`. Every scripted player rescues free survivors, keeps food stocked and builds a workplace only when a settler is free. The runner class is `tools/headless_run.gd`.
- Debug builds (`game/debug/debug_keys.gd`): F3 developer overlay (flows, heat, fuel, surge, exposure, workers), F1 +50 wood/stone/food into storage, F2 finish every open plot (delivered through the normal command), F4 fast-forward 5 game minutes at 16x (again: stop), F9/F10 jump to the Cold Surge warning/arrival. F5-F8 stay free for the editor.
- `tools/balance_report.tscn` (headless, no window): prints the spec 14 balance checks and pacing table; the same evaluator backs `tests/game/test_balance_checks.gd`.
- Plots: `ConstructionSite.requires_site` and `requires_surges` decide when a plot opens (game layer). Test fixtures that build by command open the plot with `construction.start_site` first.
- `tools/perf_probe.tscn`: headless, times the simulation tick in the fully built camp during a Cold Surge; with a window (ask first) also frame rate, draw calls and primitives.
- `tools/weather_preview.tscn`: rendered weather comparison frames; opens a window, so ask first.
- `tools/terrain_preview.tscn`: rendered frames of the terrain (camp, frost line close-up, pass, camera-side walls, the areas) with each view's draw calls and primitives, with and without the terrain, into `.godot/terrain_qa/`; opens a window, so ask first (13A-13D: announced bounded runs are allowed).
- `tools/ui_preview.tscn`: rendered frames of the storage and inventory panels at the three logical sizes into `.godot/ui_qa/`; opens a window, so ask first.

## Workflow

- Work one phase at a time (see [ROADMAP.md](ROADMAP.md)). Stop after each phase for approval.
- Verify through CI: push the phase branch and read the GitHub Actions run. Do not open local Godot windows (playtests, rendered frames) without asking the user first. Never claim a test passed unless it ran.
- Work happens on a branch per (sub)phase; it is merged into `main` only after the user approves.
- Commits: small, prefixed by phase (`P2: enforce backpack capacity`). Author is **mohi16** only, email `75882258+mohi16@users.noreply.github.com` (repo is public).
- Never commit `.godot/`, build output or secrets.
- Log decisions in [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md).

## Commands

```powershell
# Import + compile check + all tests (headless, --fixed-fps 60 so game time is deterministic)
./tools/run_tests.ps1
# One test script
& "D:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --fixed-fps 60 -s addons/gut/gut_cmdln.gd -gselect=test_simulation
```
