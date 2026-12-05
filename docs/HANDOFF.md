# Handoff: Phase 8B in progress (2026-12-06)

Read `AGENTS.md` first (it wins over this note on workflow), then `PROJECT_FROSTLINE_SPEC.md` section 12 (Workers, Population and food) and 18 (Phase 8). Delete this file when 8B is merged.

## Rules that must not slip

- **Author is mohi16 only** (`75882258+mohi16@users.noreply.github.com`). No Claude author, no `Co-Authored-By`, no "Generated with" lines, ever.
- Phase work happens on a branch, verified by CI (push, read the GitHub Actions run), merged into `main` **only after the user approves**. Stop after each (sub)phase.
- Never open a Godot window without asking (playtests, rendered probes). Headless runs are fine.
- Never claim a test passed unless it ran. Commands are in `AGENTS.md`; the full suite takes about 4 minutes headless (`--fixed-fps 60`).

## Where things stand

| | State |
|---|---|
| `main` | `03046db`: everything through Phase 8A (gathering redesign, 7B-7E tuning and measurement, survivors/population/food), CI green 222/222 |
| Phase 7 gate | **Pending**: needs 5+ outside playtesters (`docs/PLAYTEST.md`). Deferred at the user's instruction (logged in DEVELOPMENT_LOG.md). Its result still decides whether the core loop needs fixing |
| `phase-8b` | Branched from `main`; 8B complete, pushed for CI |

## Phase 8B scope (agreed plan)

Workers: professions, lumber camp, task scheduling, navigation, physical transport. 8C afterwards: fishing station and frozen lake, workers reacting to cold and Cold Surges, more productivity modifiers.

## Done on phase-8b (compiles; simulation tests pass)

- **Data:** `ProfessionDef` (`data/professions/`, lumberjack: wood, axe); `BuildingDef.worker_slots / profession / work_radius`; `lumber_camp.tres` (25 wood / 10 stone, heat demand 1, priority 2, 1 slot, radius 16 m); Workers balance group (base productivity 0.4, bounds 0.1-2.0, speed x0.75, carry 8, unload 0.15 s/unit).
- **Simulation:** `Harvesting.strike(..., speed)` scales the swing cooldown (speed 0 = "stopped"). `Workforce` (`sim/population/workforce.gd`): idle settlers auto-take free slots in join order; states idle / working / starving / no_heat (exactly 0 output); productivity = base x food efficiency x chilled recovery, clamped; worker inventories `wkr_<settler>` in the ledger (count in conservation); saves. Wired into `Simulation` (tick after population, saved as "workforce"). `tests/sim/test_workforce.gd` **5/5 pass**.
- **Game:** `PathPlanner` (circle detours around standing trees/rocks, deterministic, headless-safe; shortcut noted). `Worker` (`game/workers/worker.gd/.tscn`): claim tree -> walk -> strike at its productivity -> collect drops into its inventory -> carry to the nearest depot -> unload; stands still when productivity is 0. `worker_visual.gd` shows the carried stack. `TaskScheduler` (node in main.tscn): spawns a Worker per employed settler, one claim per tree, steps workers each physics frame or via `step()` when `manual_step` (the headless runner sets it).
- **Level:** `LumberCampSite` at (7, -9), opens after relay 1 (inside its thaw zone, near the start trees). Third reserve fire `bld_reserve_fire_west` at (-11, 0) (the camp's heat demand would otherwise make the prepared player lose a building in the surge: pre-surge demand 3.5 x2 = 7 vs 6). Bots' plot lists, `perf_probe` and `weather_preview` include both new plots.
- **Presentation:** settler figures disappear when a settler is employed (the Worker shows them); HUD settlers line shows how many are working; debug overlay lists workers.
- **Headless runner** steps the scheduler with its own clock.

## Next steps

Fixture, tuning (base productivity 0.16: 8.0 wood/min), bot stall fix, worker fixes (own logs only, status label, storage full) and docs are done. Roadmap reordered (8C, then 8D readability pass, then the Phase 7 gate). Remaining: read the CI run for `phase-8b`, offer a playtest window (ask first), then wait for the user's approval to merge. Delete this file when merging.

## Pending user requests to remember

- Replace many texts with icons (wood/stone/food) in a later phase: noted in ROADMAP.md (Phase 13) and in memory.
