# Project Frostline

Single-player 3D survival settlement builder. **Push the frost line back.**

- Engine: **Godot 4.7.2 stable, standard (non-.NET)**, Mobile renderer, GDScript only.
- Tests: GUT 9.7.1 (`addons/gut/`).
- Full design and rules: [PROJECT_FROSTLINE_SPEC.md](PROJECT_FROSTLINE_SPEC.md) (source of truth).

## Quick start

Install tools per [docs/SETUP.md](docs/SETUP.md), then:

```powershell
./tools/run_tests.ps1
```

Open the project in the Godot 4.7.2 editor and press F5 to play.

Debug builds (editor, F5): **F3** toggles the developer overlay (flows, heat, fuel, surge, exposure), **F9** starts the Cold Surge warning now, **F10** starts the surge now.

The top-left goal line walks you through Region 1; storage shows icons and how fast each resource rises or falls, and every building plot lists what it still needs (and how much heat it will use).

Controls: WASD / arrow keys or gamepad left stick. Hold left mouse / Space / gamepad right trigger next to a tree or rock to chop or mine it (tap as the ring closes for a stronger hit); walk over the logs and stone fragments to pick them up. Berry bushes are gathered automatically. Interactions are on E (gamepad A): the prompt at the bottom names the highlighted target. Press E at the storage depot (orange flag) to open storage: click a resource to move it to the other side (1, 5 or All; Shift-click moves all; you can also drag it across), deposit everything, or take what open plots need (the wood kept for the fires stays unless you choose "Take anyway"). Esc opens the game menu: save to one of three slots, load a slot or the autosave (the game saves itself every 3 minutes and when you quit), resume or quit. Tab (gamepad Y) shows your backpack (24) and lets you drop things you don't want; The Tab panel also lists your settlers: what each one is doing or why they are idle, with buttons to put them to work or take them off work. H shows the heating overlay (coverage rings, fire circles) and a details panel (fuel, demand, shortages, settlers, net flows); the goal at the top lists what is still missing, O (gamepad d-pad up) shows where it is, and short tips at the bottom left explain things as they come up (X / gamepad X closes one); hold E at a glowing building plot to deliver materials (let go to stop); press E to rescue a freed survivor or inspect a building; hold C (gamepad B) on a plot to cancel and get the materials back. Away from fires you lose warmth; the bottom-left bars show warmth and health. Survivors frozen in ice blocks wait beyond the frost line: thaw their ground, then walk up to rescue them once a shelter has a free bed and storage holds food. Settlers eat 2 food per minute each (you too, once anyone has joined). Build the lumber camp (after the first relay) and an idle settler becomes a lumberjack: they chop trees near the camp and carry the wood to storage on their own, but stop when the settlement starves or the camp is unheated. Hold the tool at an ice hole on the frozen lake south-west of camp to fish; after the first Cold Surge a fishing station there puts a settler to work catching food. Workers caught beyond the frost line by a Cold Surge wait it out in a shelter. If you freeze, you wake at camp (or your last warm shelter) and your pack waits under a light beam where you fell. Heat thaws the ground around your camp: walking is faster on thawed ground and faster still on old roads, and thawing new ground uncovers buried supply caches.

## Docs

| File | Purpose |
|---|---|
| [AGENTS.md](AGENTS.md) | Rules for anyone (human or AI) changing code |
| [GAME_DESIGN.md](GAME_DESIGN.md) | Design summary |
| [ECONOMY.md](ECONOMY.md) | Economy rules and calibration log |
| [ROADMAP.md](ROADMAP.md) | Phase status |
| [ASSETS.md](ASSETS.md) | Asset licensing register |
| [DEVELOPMENT_LOG.md](DEVELOPMENT_LOG.md) | Decisions and phase reports |
| [docs/PLAYTEST.md](docs/PLAYTEST.md) | Phase 7 playtest script, checklist and gate criteria |
