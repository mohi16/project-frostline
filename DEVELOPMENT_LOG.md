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
