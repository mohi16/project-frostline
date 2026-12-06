# PROJECT: FROSTLINE

## 0. One-sentence pitch

**Push the frost line back.** Every unit of heat you produce visibly thaws the frozen world around your settlement — and every Cold Surge tries to take that ground away again.

Everything in this document serves that sentence. If a feature does not make heat, territory, or the struggle to hold it more interesting, it waits.

## 1. Your role

Act as a senior game developer, gameplay designer, economy designer, software architect and QA engineer.

We are developing an original, commercially viable, single-player 3D survival and settlement-building game.

You implement the game incrementally, keep the architecture clean, test what you build and document decisions.

Work strictly in phases. Each phase must produce a functional, testable version of the game before the next phase begins. Never attempt the whole game in one pass.

## 2. Game vision

Working title: Project Frostline.

A catastrophic climatic event has buried civilization under ice and snow. The player begins as a lone survivor with basic tools and no permanent shelter.

The player survives, gathers resources, taps geothermal heat, rescues survivors, builds a settlement, automates production and gradually reclaims the frozen world.

The game combines:

- Satisfying manual resource gathering.
- Visible resource transportation.
- Heat as territory: the heated area is the player's land.
- Incremental settlement expansion.
- Meaningful survival pressure.
- Worker automation.
- Exploration and discoveries uncovered by thawing.
- Equipment and technology progression.
- Visible environmental transformation.

It must be immediately understandable, satisfying for five minutes, and deep enough for several hours.

### 2.1 Signature mechanic: the Frost Line

This is the game's identity. Treat it as a core system, not decoration.

- The settlement's heated area is the player's territory. Its edge — the frost line — is clearly visible on the ground.
- **Inside the frost line:** snow melts, ground thaws, movement is faster, buildings work, workers are safe, warmth recovers slowly.
- **Outside the frost line:** deep snow, slower movement, cold exposure, wildlife.
- **Thawing reveals things.** When ground thaws for the first time it can uncover buried supply caches, scrap, old roads, survivor traces and map fragments. Expanding heat is a reward loop of its own, alongside construction.
- **Thaw changes logistics.** Movement speed multipliers (configurable):
  - Deep snow: 0.8×.
  - Thawed ground: 1.0×.
  - Cleared or built path: 1.15×.
  These apply to the player and workers, so heat expansion directly improves the economy through `logistics_efficiency`.
- **Cold Surges push the line back.** When heat supply is insufficient, the outermost heated zones refreeze gradually (configurable, initially ~20 seconds from fully thawed to frozen). Buildings in refrozen ground pause. Nothing is destroyed. Ground re-thaws automatically when heat returns.
- The player should be able to judge the settlement's health at a glance by looking at the frost line.

## 3. Business model

Premium, one-time purchase. Desktop PC first. Mobile later as premium or as a free demo with a one-time unlock.

No energy timers, ads, loot boxes, premium currencies or offline timers that pressure the player to return.

The economy is designed for play sessions, not retention mechanics. A free-to-play model would require a different economy; if this changes, it must be decided before Phase 7.

## 4. Originality and intellectual property

Develop an independent game with its own creative identity.

General inspiration from survival, arcade-idle, exploration and settlement-building genres is acceptable.

Do not reproduce proprietary assets, characters, maps, building designs, interfaces, animations, sounds, branding, source code, distinctive audiovisual elements or the names of signature events from existing games. The major storm event in this game is called a **Cold Surge**.

Use only original, appropriately licensed or procedural placeholder assets. Maintain an asset licensing register in ASSETS.md.

Treat the working title as temporary until trademark availability has been checked.

## 5. Platform and technical decisions

These are decisions, not suggestions. Changing one requires a written reason in DEVELOPMENT_LOG.md.

### 5.1 Platform

| | Decision |
|---|---|
| Primary | **Windows 10/11 x64, sold on Steam** |
| Secondary, near-free | Linux x64 / Steam Deck (native Godot export, same build pipeline) |
| Later, conditional | Android, then iOS — only after the PC version has passed the Phase 7 gate and is in Early Access or released |
| Not planned | Web, consoles, macOS (macOS only once revenue justifies Apple's developer program and notarization) |

Why PC first:

- The premium model (section 3) sells on Steam. Premium mobile games rarely do.
- The survival-builder audience that wants depth is on PC.
- Iteration, debugging and playtesting are much faster on desktop.

Keeping mobile possible costs little if these constraints hold from Phase 1:

- **Mobile rendering method** on every platform.
- **Gamepad support from Phase 1.** Analog-stick movement is the same input shape as a future virtual joystick, and it makes the game Steam Deck compatible.
- **UI readable at 1280×800** (Steam Deck), with scalable layouts.
- **Performance budget** (starting values, re-measured at Phase 7):
  - 60 fps at 1080p on integrated graphics (Intel Iris Xe class) and at 800p on Steam Deck.
  - Typical settlement view: under ~300 draw calls and ~150k visible triangles.
  - Simulation tick under 2 ms with 50 workers.
- **No C#** (see 5.3).

### 5.2 Engine

- **Godot 4.7.2 stable, standard (non-.NET) build. Pinned.** Never use a beta, RC or dev build.
- Record the exact version in README.md, AGENTS.md and the CI workflow.
- Upgrade the engine only at a phase boundary, on a separate Git branch, after all tests pass on the new version.
- **Mobile rendering method.** Accepted trade-offs: no SDFGI, VoxelGI or volumetric fog, and a limited number of dynamic lights per mesh. Therefore:
  - Blizzards and Cold Surges use depth/height fog, particles and post-processing, not volumetric fog.
  - Warm settlement light comes mainly from emissive materials and a few real lights, not one omni light per window.
- **Renderer review after Phase 7:** use the Phase 7 visual and performance playtest to decide whether to stay on Mobile or move the PC build to Forward+. Record the decision and its measurements in DEVELOPMENT_LOG.md.
- Use built-in physics, navigation and animation. No third-party physics or navigation.
- Camera: orthographic, angled (isometric-style).

### 5.3 Language and data

- **GDScript only, statically typed.** Set `debug/gdscript/warnings/untyped_declaration` to **Error** in project settings so untyped code cannot be committed.
- **No C#.** In Godot 4, C# export to Android and iOS is still experimental and web export is unsupported. It would also add a .NET toolchain for no gain at this project's scale.
- **Escape hatch:** if profiling proves one system too slow, port only that system to C++ via GDExtension (godot-cpp). Never pre-emptively.
- **Definitions and balance:** Godot Resources (`.tres`) under `data/`. Read-only at runtime.
- **Save files: JSON, never Resources.** Loading a `.tres`/`.res` file can execute embedded scripts, so a shared or tampered save could run code. Saves are versioned JSON with a migration function per version.
- **JSON precision:** Godot's JSON parser returns every number as a float, which is exact only up to 2^53. Store any integer that can exceed that — RNG seeds and states, large counters — as a **string**, and convert explicitly on load.
- **Entity IDs are strings** (e.g. `"bld_12"`). JSON object keys are always strings, so integer-keyed dictionaries would silently change key type after a save/load round trip.
- **Validate saves before restoring anything.** A save file is untrusted input. Check schema version, required fields, types, value bounds, ID format and that every referenced ID exists. If validation fails, restore nothing from that file, keep the current state, and offer the previous valid save.
- **Resource amounts are integers in milli-units** (1 wood = 1000). No floats for stock.
- **Fractional remainders are preserved.** Rates are per minute; converting to per-tick amounts leaves fractions (8 wood/min at 10 Hz = 13.33 milli-units per tick). Each producer and consumer carries its remainder to the next tick, so no production is lost to truncation. Remainders are part of saved state.

### 5.4 Tooling

- **Git**, initialized in Phase 1. `.gitignore` excludes `.godot/` and build output.
- **Git LFS from the first commit** for binary assets via `.gitattributes`: `*.png *.jpg *.webp *.wav *.ogg *.mp3 *.glb *.gltf.bin *.blend *.fbx *.ttf *.otf`. Retrofitting LFS onto existing history is painful.
- **Tests: GUT 9.7.1** (Godot Unit Test, MIT license), the release for Godot 4.7, installed from the GitHub release tag — not the Asset Library, which may serve the 4.6 build. Committed under `addons/gut/`. All tests and the economy simulation run headless from the command line using the `_console.exe` Godot binary on Windows.
- **Pinned development dependencies:**

  | Tool | Version | Notes |
  |---|---|---|
  | Godot | 4.7.2 stable, standard | Portable zip in a fixed folder |
  | GUT | 9.7.1 | From GitHub release |
  | Git for Windows | current release at setup, recorded exactly | Includes Git LFS |
  | Git LFS | bundled version, recorded exactly | Run `git lfs install` once |

  Exact installation steps for a fresh Windows machine live in `docs/SETUP.md`. A new machine must reach a passing test run by following that file alone.
- **CI: GitHub Actions**, added at the end of Phase 1 once tests pass locally. On every push: download the pinned Godot Linux headless binary (cached), import the project headless, fail on script parse/compile errors, run all GUT tests, run the architecture checks. CI must never be required to pass for a local commit, but a failing CI run blocks phase sign-off. LFS handling in CI is decided when the first binary assets that tests depend on are committed.
- **3D assets:** Blender → glTF 2.0 (`.glb`). **Audio:** `.ogg` for music and ambience, `.wav` for short SFX.
- No backend services, analytics SDKs, multiplayer infrastructure or paid APIs. No other third-party addons without a logged reason.

### 5.5 Serializable from day one

Every stateful system keeps its state in plain data and exposes `to_save_data() -> Dictionary` and `load_save_data(data: Dictionary) -> void` from the phase in which it is introduced. The full save system comes in Phase 10, but no system may be designed in a way that cannot be saved and restored.

## 6. Visual direction

Stylized low-poly 3D with a distinctive identity. Avoid photorealism.

- Snow-covered mountains and forests, frozen lakes and rivers.
- Abandoned industrial and scientific infrastructure.
- Wooden alpine shelters, geothermal springs, insulated heating pipelines.
- **Inside the frost line:** exposed earth, grass, steam, orange and amber light.
- **Outside:** cold blue, white and muted teal.
- The frost line itself must be readable at a glance: a clear edge of melting snow, frost crystals, steam.
- Clearly distinguishable resources and interactive objects.
- Readable silhouettes and satisfying animations.

The world should feel hostile but beautiful. The settlement should visibly transform from a desolate frozen landscape into a warm, living community.

Use simple procedural geometry and placeholders early. Do not polish graphics before the gameplay is proven — but do make core interactions *feel* good early (see Phase 2).

## 7. Core gameplay loop

1. Explore beyond the frost line.
2. Gather resources.
3. Transport them home.
4. Build infrastructure.
5. Produce heat.
6. Push the frost line out — thaw ground, reveal what is buried.
7. Rescue survivors.
8. Automate production.
9. Prepare for the next Cold Surge.
10. Hold the line.
11. Unlock new territory.

Repeat with increasingly interesting challenges.

The player directly controls a character in the world rather than mainly interacting with menus.

### Player interactions

*Revised 2026-12-06 (QOL Update 1, after playtest 1: players spent resources by walking past plots and storage without meaning to).* Walking somewhere never spends or moves resources:

- Automatic: picking up logs, fragments and fish lying on the ground; foraging.
- Held tool input: chopping, mining, fishing.
- Interact input (E / gamepad A) on one highlighted target, named in an on-screen prompt: hold to deliver construction materials (release stops at once), hold to use storage, hold to take a supply cache or the dropped pack, press to rescue a survivor or inspect a building. A held interaction never switches to another target; after it ends, the next one needs a new press.

No repetitive button presses: one hold delivers a whole load.

### Guidance

*Added 2026-12-06 (QOL Update 1, after playtest 1: the tester did not know what to do next or that fires burn stored wood).* The objective names the goal and its sub-objectives with real quantities: per material delivered of total, what the backpack carries, what storage can spare above the fuel reserve and what is still to gather, then the next priority ("gather 10 stone - you have enough wood"); a plot that is not open says what opens it. O (gamepad d-pad up) shows a light column on the objective's place for a few seconds (also when a new goal starts); while the place is off screen a small arrow at the screen edge points to it. Mechanics are introduced by short tips when they first matter, one at a time, each closing when the player does what it explains or with X (gamepad X): gathering, storage (opening, putting in, taking out), delivering, fuel (fires burn wood from storage; shows how long the stored wood lasts and waits until the player stores wood), heat coverage, supply caches, rescuing, settlers at work, the Cold Surge. The goals after the first buildings are suggestions; plots open by their own rules and can be built in any order.

Collected resources stack physically on the player's backpack or transport sled.

Gathering and delivery give immediate visual and audio feedback.

Construction visibly progresses as materials are delivered.

## 8. World and regions

Only implement Region 1. Regions 2–5 are design hypotheses: each must introduce a genuinely new mechanic, not just higher costs. Validate each hypothesis with a prototype before building the region.

### Region 1: Frozen Forest (implement)

- Trees, loose stone, forageable food, frozen fishing lake.
- Abandoned campsite with a weak permanent warm spot (a smoldering stove, ~3 m radius, no fuel needed) so the player can never be stranded without heat.
- Small geothermal spring near the campsite.
- Buried caches within thawable range.
- First survivors.
- Mild blizzards and the first Cold Surges.

### Region 2: Abandoned Mountain Village (hypothesis)

- **New mechanic: salvage or restore.** Ruins can be dismantled for scrap metal (fast, finite) or restored as housing (slow, permanent). The player chooses per building.
- Wolves. Stronger storms. Additional survivors.

### Region 3: Industrial Valley (hypothesis)

- **New mechanic: pressure network.** Heat pipelines have throughput limits; routing heat becomes a spatial puzzle. Steam also powers machines.
- Abandoned factories, underground heating infrastructure, infrastructure failures, industrial automation.

### Region 4: Frozen Research Zone (hypothesis)

- **New mechanic: expeditions.** Targets lie far beyond any frost line. The player plans trips with portable heaters, fuel and sled capacity; carry weight trades off against fuel.
- Extreme temperatures, scientific equipment, rare resources, advanced geothermal technology.

### Region 5: The Deep Freeze (hypothesis)

- **New mechanic: heat decays with distance.** Holding territory needs relay stations and careful network design. Endgame restoration projects reclaim a large structure.
- High-risk, high-reward exploration.

## 9. Player survival

The player has:

- Health (max 100).
- Warmth (max 100).
- Stamina only if it demonstrably improves gameplay.

No hunger, thirst or sleep meters for the player.

Formula:

```
warmth_loss_per_second = base_exposure × weather_multiplier × region_multiplier × insulation_multiplier
```

Starting parameters (all configurable):

| Parameter | Value | Result |
|---|---:|---|
| Base exposure | 1.0 /s | — |
| Clear weather | 0.75 | 0 warmth after ~133 s |
| Normal snowfall | 1.0 | ~100 s |
| Heavy snowfall | 1.5 | ~67 s |
| Blizzard | 2.5 | ~40 s |
| Cold Surge (outdoors) | 4.5 | ~22 s |
| Region 1 multiplier | 1.0 | — |
| Starting insulation | 1.0 | — |
| Winter coat (tier 1) | 0.8 | — |
| Insulated coat (tier 2) | 0.6 | — |
| Minimum insulation bound | 0.4 | — |
| Health loss at zero warmth | 2 HP/s | ~50 s more before death |
| Warmth recovery near heat source | 8 /s | full in ~12 s |
| Warmth recovery inside frost line (not at a source) | 1 /s | slow, but never losing |

Design intent: warmth is a soft leash. A normal 25–40 second gathering trip outside the frost line costs a noticeable but safe chunk of warmth. Going far beyond the frost line is a real decision.

### Death and recovery

- Respawn at the last safe location (the most recently used heated shelter; before the first shelter, the starting campsite).
- All carried resources drop at the death location as a recoverable cache. 25% of that cache is lost.
- The cache stays until collected. Only one cache exists at a time; a newer death replaces the older cache.
- Buildings, technology and stored resources are always preserved.
- Because carried goods stay at the death site, dying can never transport resources home.

## 10. Weather and Cold Surges

### Weather states

Clear, normal snowfall, heavy snowfall, blizzard. Weather affects player warmth, settlement heat demand, outdoor productivity, visibility and movement.

Weather only progresses while the game is running. No offline simulation.

### Cold Surge

The game's major recurring event. Its job is to test whether the player can hold the frost line.

Initial balance (configurable):

- First Cold Surge at ~10:00 after a new game starts.
- Warning and visible countdown 3:00 before arrival.
- Duration: 180 seconds.
- Settlement heat demand multiplier: 2.0.
- Outdoor exposure: weather multiplier 4.5.
- Workers outside the frost line return to shelter.
- Outdoor worker productivity inside the frost line: 0.25×.
- Later intervals and severity depend on progression milestones.

**What a prepared player does** (must be achievable inside the 3-minute warning): stockpile fuel and add heating capacity. At ~10 minutes a typical settlement needs ~3 heat normally, 6 during the surge. Two extra campfires plus ~30 stockpiled wood is enough. Manual gathering produces 54–87 wood in 3 minutes, so preparation is achievable.

**What happens to an unprepared settlement:**

- Under-heated edges refreeze; buildings there pause.
- Survivors become *chilled*: 50% productivity for 2 minutes after the surge.
- Some equipment may need repair.
- Nothing is permanently destroyed. Nobody dies from a single surge.

After the surge, the player must be able to see what was lost and how to recover it.

### Wildlife (Phase 11)

Wolves roam outside the frost line, telegraph aggression, threaten exposed players and workers and retreat from fire, watchtowers and other deterrents. Later: bears and other threats.

Combat stays simple and secondary to resource management and survival.

### Infrastructure failures (later regions)

Frozen pipes, generator failures, damaged heating, maintenance. Failures must be understandable and preventable or repairable. No excessive random interruptions.

## 11. Resource economy

The economy is one of the most important parts of this project.

No exponential number inflation, artificial waiting or repetitive grinding. Balance production, consumption, investment, storage and risk.

### Initial resources

Only wood, stone and food. Introduce more gradually: scrap metal, refined metal, mechanical components, insulation, electrical components, advanced energy.

At most five or six actively relevant resources during any early stage.

### Resource purposes

- **Wood:** construction, fuel heating, equipment.
- **Stone:** construction, heating infrastructure, defenses.
- **Food:** population, worker productivity, expedition preparation.
- **Advanced resources:** technology and more efficient infrastructure.

### Principles

- Every resource has at least one source and one meaningful sink.
- Early resources stay relevant (construction, maintenance, crafting, conversion) but become much easier to acquire over time.
- The player gradually shifts from manual labor to management, exploration and strategic decisions.

## 12. Economy algorithm

Stock-and-flow simulation:

```
net_flow = production + imports - consumption - construction - maintenance - exports
```

Never clamp stocks as the transaction mechanism — a clamp silently destroys overflow and hides unmet demand. Every transaction is resolved explicitly:

```
# Production / deposits
accepted = min(amount, free_capacity)
rejected = amount - accepted      # stays with the producer: worker holds it, building pauses

# Consumption
fulfilled = min(demand, available_stock)
unmet     = demand - fulfilled    # reported as a shortage; drives shortage effects
```

Conservation invariant, checked by automated tests:

```
stored + reserved + carried + held_by_workers + dropped_caches
  = starting_stock + total_produced - total_consumed - documented_losses
```

`documented_losses` covers only rules stated in this document (e.g. the 25% death-cache loss).

- All transactions go through one central resource management system.
- Transfers between inventories, buildings and storage conserve resources and are never counted as production.
- Rates are configured in units per minute and converted to the simulation tick internally.
- Use fixed-point integers or reliable fractional accumulation.
- Never allow negative inventories, duplicated resources or inconsistent transaction states.

### Manual gathering

- Wood: ~2 units per gathering cycle; cycle ~2 seconds.
- Starting backpack: 12 units.
- Full collect-and-deliver cycle: 25–40 seconds.
- Effective manual wood rate: ~18–29 units per minute.

```
effective_manual_rate = delivered_units / complete_round_trip_duration
```

Productivity depends on travel distance, terrain (snow vs thawed vs path), gathering speed, carry capacity, tool efficiency and weather. Balance on round trips, never on theoretical harvest speed.

### Workers

An initial worker produces ~6–10 units per minute including transport. Workers start less productive than an actively controlled player.

```
production_rate = base_rate × skill × equipment × warmth_efficiency × food_efficiency × weather_efficiency × logistics_efficiency
```

Every multiplier has bounds. For a *working* worker, cap the combined multiplier (initially 0.1×–2.0×) so stacked bonuses cannot run away.

Stopped, injured, sheltering, starving-stopped or idle workers are a **state**, not a multiplier: they produce exactly 0 and the formula is not evaluated.

**One simulation mode in Region 1.** All Region 1 workers physically gather and deliver. An abstracted simulation for distant regions comes only when a second region exists, must use the same production function, and must have an automated test proving that switching modes neither loses nor duplicates resources.

### Population and food

- Each survivor consumes **2 food per active gameplay minute**. Include the player once the settlement food system exists.
- A basic fishing worker produces ~8 food/min, so one fisher feeds about four people. Roughly a quarter of the workforce goes to food early on.
- Forage nodes let the player gather food manually (~1 food per cycle).
- Starting food stock: 20.
- Shortages reduce productivity gradually (down to 50% over ~3 minutes), then cause work stoppages and illness. No deaths from brief shortages.
- Recruiting requires housing capacity and is limited by food supply.

### Heat economy

Heating is a central mechanic and drives the frost line.

```
total_heat_demand    = sum(connected building heat requirements + relay upkeep) × weather_multiplier
available_heat       = sum(min(source_capacity, source_fuel_limited_output))
heat_deficit         = max(0, total_heat_demand - available_heat)
fuel_consumption     = fuel_heat_output × fuel_conversion_rate
```

Starting parameters:

| Item | Value |
|---|---:|
| Campfire heat capacity | 2 heat |
| Fuel conversion rate (campfire, stove, emergency) | 1.5 wood per heat unit per minute |
| Geothermal station capacity | 6 heat, no fuel |
| Heat relay upkeep | 0.05 heat per metre of heat radius (10 m relay = 0.5 heat) |
| Cold Surge demand multiplier | 2.0 |

Rules:

- Sources never exceed their capacity. Unlimited fuel cannot make an undersized heater produce more.
- Before geothermal, a ~3-heat settlement burns ~4.5 wood/min — a real cost that geothermal removes. That makes geothermal a meaningful upgrade.
- Wood becomes an emergency and supplementary fuel, not an endless tax.
- When supply is short, prioritize residential shelters, then food, then other production. Lowest-priority, outermost zones refreeze first.
- Heat sources and relays have a heat radius; the union of radii is the frost line.
- Territory is never free: relay upkeep scales with radius, so a larger frost line always costs more heat. The player chooses between expanding and keeping a compact, efficient settlement.
- Each relay's area is one refreeze zone. Do not build a per-cell thermal grid unless playtesting shows relay-based zones are insufficient.

The player can always see: heat demand, heat output, expected wood use per minute, unheated buildings, and how many minutes the fuel stock lasts.

### Storage

Initial central storage: 60 wood, 40 stone, 40 food. Storage buildings increase it.

- Construction sites accept deliveries directly, so storage limits never block building.
- When storage is full, workers pause or hold materials. Resources never disappear silently. The player sees a clear indicator.
- Storage upgrades must matter before Cold Surges and expansion projects.

### Construction transactions

- Every building has a material cost, delivered incrementally.
- Delivered materials are reserved for that project only.
- Progress visibly matches delivered materials.
- Cancelling returns reserved materials, unless a cancellation cost is clearly shown.
- Repeated interactions never cause duplicate transactions.

## 13. Initial construction economy

| Building | Wood | Stone | Heat | Purpose |
|---|---:|---:|---:|---|
| Campfire | 8 | 0 | +2 (fuel) | Personal warmth, small frost line |
| Basic shelter | 12 | 4 | −1 | Safe respawn, housing for 2 |
| Storage expansion | 15 | 5 | 0 | More capacity |
| Lumber camp | 25 | 10 | −1 | Automated wood |
| Fishing station | 15 | 10 | −1 | Food |
| Geothermal station | 25 | 15 | +6 | Sustainable heat (on spring) |
| Heat relay (10 m radius) | 20 | 15 | −0.5 | Extends the frost line |
| Workshop | 40 | 20 | −2 | Tools and equipment |
| Greenhouse | 45 | 25 | −3 | Sustainable food (~12 food/min) |
| Watchtower | 30 | 20 | 0 | Wildlife deterrent |

These are initial test values. Trees, loose stone and forage near the starting campsite must make it impossible to softlock: the first campfire and shelter must be buildable from what is freely gatherable.

### Upgrades

```
upgrade_cost(level) = ceil(base_upgrade_cost × 1.55^(level - 1))
```

**Upgrades must be strong enough to be worth buying.** A +25% output bump on an 8/min worker adds only 2/min, which makes even the first 20-cost upgrade take 10 minutes to pay back — far outside the target. Therefore every production upgrade level must do at least one of:

- Add one worker slot (the default for production buildings).
- Increase output by at least 50% of base capacity.

Worked example — lumber camp, base upgrade cost 20, each level adds one worker (8 wood/min, eats 2 food/min ≈ 6/min net):

| Level | Cost | Added net production | Payback |
|---:|---:|---:|---:|
| 1 | 20 | ~6/min | ~3.3 min |
| 2 | 31 | ~6/min | ~5.2 min |
| 3 | 49 | ~6/min | ~8.2 min |
| 4 | 75 | ~6/min | ~12.5 min |

Payback naturally rises from early-game into mid-game targets, which is the intended curve.

Other levels may instead unlock equipment, resource types, lower maintenance, larger heat radius or more storage. Separate scaling per resource when needed. Cap ordinary buildings at 3–5 meaningful levels. After the cap, progression comes from technology, more buildings and new regions.

### Payback

```
payback_time = upgrade_cost_in_equivalent_resources / additional_net_production_per_minute
```

Targets: early 2–5 min, mid 5–12 min, late 10–25 min. Weight resources by acquisition effort, not one-to-one. Include maintenance and consumption (e.g. the added worker's food). Defensive and survival upgrades are valued by risk reduction instead.

Payback targets are **test assertions**, not a pricing formula. Set costs and effects by design, then verify payback in the simulation. Do not derive every cost from one payback formula — that makes all upgrades equally good and removes the choice.

## 14. Progression and balance

### Pacing targets

| Milestone | Target |
|---|---|
| First resource collected | < 10 s |
| First construction | < 1 min |
| First warm shelter | 2–3 min |
| First buried cache revealed by thaw | 3–5 min |
| First survivor | 4–6 min |
| First automated worker | 6–9 min |
| Cold Surge warning | ~7 min |
| First Cold Surge | ~10 min |
| Geothermal station | 10–15 min |
| First major territory unlock | 15–25 min |

```
estimated_acquisition_time = sum(missing_quantity / effective_acquisition_rate)
```

Use it for single-character sequential gathering. Account for parallel production when workers exist.

### Balance sanity checks

These must hold. Verify them with automated tests or the headless simulation, not by inspection. Each check becomes mandatory in the phase shown; do not test a check before its systems exist.

| Check | Mandatory from |
|---|---|
| Unheated player, normal weather, starting clothes: warmth reaches 0 in 90–120 s | Phase 4 |
| No early building needs more than ~2 minutes of identical manual gathering | Phase 7 |
| Pre-geothermal heating costs 15–30% of early wood income | Phase 7 |
| A player who prepares during the warning survives the first Cold Surge with no paused buildings | Phase 7 |
| A player who ignores the warning recovers to pre-surge production within 3 minutes after it ends | Phase 7 |
| One fisher feeds 3–5 survivors | Phase 9 |
| Production upgrades meet the payback targets in section 13 | Phase 9 |
| Survivor and worker pacing milestones are met | Phase 9 |

### No grinding

When repetition becomes excessive, introduce automation, larger backpacks, better tools, shorter routes (thawed paths), or better processing. Progression must change how the game is played.

### No runaway

Control accumulation through food demand, construction, heat demand, storage limits, maintenance, new material requirements and expeditions. Never delete resources artificially, add hidden taxes or raise prices because of a large stockpile. Rules stay predictable.

### No death spirals

The player always has a way back:

- Manual gathering is always available.
- Basic resources regenerate.
- The starting campsite's warm spot never goes out.
- A minimal shelter can always be re-established.
- Critical equipment can be repaired; injured workers recover.

## 15. Economy simulation and telemetry

Build this in two steps.

**Step 1 (Phase 7, before workers): lightweight.**
- Headless runner using the same rules and configuration as the game.
- Deterministic ticks, seeded randomness.
- Automated tests for transaction invariants: conservation, no negatives, no duplicates, construction reservations, storage caps, accepted/rejected/unmet accounting.
- The balance sanity checks from section 14 that are mandatory by Phase 7.
- Developer debug overlay:

```
Wood: 42/60
Production: +18/min
Heating: -4.5/min
Maintenance: -2/min
Net flow: +11.5/min
Fuel lasts: 9 min
```

**Step 2 (Phase 9, after workers): full scenarios.**
- Player archetypes: efficient, casual, automation-heavy, ignores heating, over-recruits, stockpiles, ignores Cold Surge warnings.
- Track production, consumption, average stock, time at full storage, time at zero, construction times, payback, worker utilization, food and heat shortages, deaths, surge recovery time, milestone times.
- Warnings for persistent shortages, large surpluses and bottlenecks.
- Output CSV or JSON locally. No external tracking.

Simulations never replace real playtesting.

## 16. Architecture

### 16.1 Four layers

| Layer | Folder | What it is | May depend on |
|---|---|---|---|
| Data | `data/` | Definitions and balance (`.tres`). What things *are*. | nothing |
| Simulation | `sim/` | Plain GDScript classes (`RefCounted`). Economy, heat, frost line zones, weather, survival values, population. Deterministic. | Data |
| Game | `game/` | Nodes: player, buildings, workers, wildlife, world. Movement, physics, navigation, interaction. | Data, Simulation |
| Presentation | `presentation/` | Visuals, VFX, UI, HUD, audio. | everything above, read-only |

This split is what makes the headless economy simulation, deterministic tests and save/load possible. It is the most important architectural rule in the project.

### 16.2 Rules

1. **The simulation has no direct or indirect dependency on scene objects, input, rendering or physics.** Nothing in `sim/` extends `Node`, calls `get_tree()`, uses `Input`, rendering or physics servers, loads or preloads `.tscn` scenes, or references any path in `game/` or `presentation/`. An automated architecture check scans `sim/` and fails on any of these; it runs locally and in CI.
2. **Commands in, state changes inside, events out.** The game layer sends commands — simulation methods such as `ledger.transfer(from_id, to_id, resource, amount)` that return a result (`ok` or `rejected` + reason). Only the simulation changes its own state. After a change, the simulation emits a signal describing what happened. No other layer writes simulation fields directly. Keep this as plain methods and signals — no command queue, event store or framework.
3. **Presentation never changes state.** It listens to signals and reads state.
4. **One fixed simulation tick** (10 Hz, configurable), driven from a single place with a time accumulator, independent of frame rate. The headless runner calls the exact same tick function.
5. **Integer milli-units with preserved remainders** for all resource amounts (section 5.3).
6. **Seeded randomness:** each system owns a `RandomNumberGenerator`; seeds and current states are saved (as strings) and restored, so a loaded game continues the same random sequence.
7. **Stable string IDs** for every entity. Cross-references use IDs, never node paths or object references, so saves can rebuild them.
8. **Deterministic processing order:** every tick processes entities sorted by ID, never in dictionary insertion or scene-tree order, which can differ after loading. Same seed + same commands = same result.
9. **One autoload only:** `Sim`, which owns the simulation instance and the tick loop. Any further autoload needs a logged reason.
10. **One production path:** a worker's production is credited only when the simulation accepts its deposit. The physical worker never adds resources on its own. This prevents double counting.
11. **All balance values live in `data/`**, never in code.
12. **Keep it simple enough for one person to maintain.** No generic frameworks, dependency injection containers, ECS architecture, plugin systems or speculative future systems. Pass references explicitly. Write the concrete thing the current phase needs; generalize only when a second real use appears.

### 16.3 Known gap: headless simulation vs real movement

The headless simulation cannot run physics or navigation. It models travel as round-trip time derived from distance, terrain multipliers and speed. Calibrate those values against measured in-game round trips at Phase 7 and Phase 9, and record the calibration in ECONOMY.md. Never treat simulation results as proof of game feel.

### 16.4 Folder structure

```text
project-frostline/
  project.godot
  .github/workflows/ci.yml
  addons/gut/
  data/          resources/ buildings/ upgrades/ regions/ balance/
  sim/           economy/ heat/ frostline/ weather/ survival/ population/
                 construction/ progression/ save/ core/
  game/          player/ world/ buildings/ workers/ wildlife/ input/
  presentation/  hud/ ui/ vfx/ audio/
  assets/        models/ textures/ animations/ audio/ fonts/
  tests/         sim/ game/
  tools/         headless_sim.gd and other command-line runners
  docs/
  README.md  AGENTS.md  GAME_DESIGN.md  ROADMAP.md  ECONOMY.md
  ASSETS.md  DEVELOPMENT_LOG.md
```

Adjust if technically justified, but never in a way that breaks the layer rules.

Systems (layer): ResourceLedger, ConstructionLedger, HeatNetwork, FrostLine, Weather, Population, ProgressionTracker, SaveSerializer (sim); Player, InventoryComponent, GatheringComponent, ConstructionSite, Worker, TaskScheduler (game); HUD, DebugOverlay, Feedback/VFX, Audio (presentation).

## 17. Code style and security

### 17.1 Code style

Follow the official GDScript style guide. Where this section is stricter, this section wins.

**Naming**

| Thing | Style | Example |
|---|---|---|
| Files, folders | snake_case | `heat_network.gd` |
| Classes (`class_name`), nodes | PascalCase | `HeatNetwork` |
| Functions, variables | snake_case | `get_heat_demand()` |
| Constants, enum values | CONSTANT_CASE | `MAX_WARMTH` |
| Private members | leading underscore | `_remainder` |
| Signals | past tense | `resource_deposited` |
| Resource and building IDs in data | snake_case strings | `"wood"`, `"geothermal_station"` |

**Typing and warnings**

- Static types on every variable, parameter and return value. `untyped_declaration` is an error (section 5.3).
- Zero warnings at phase sign-off. A warning is fixed, not silenced; if one must be ignored, use `@warning_ignore` with a one-line reason.
- Typed arrays and dictionaries where Godot supports them (`Array[String]`, `Dictionary[String, int]`).

**Structure**

- Script member order per the style guide: signals, enums, constants, `@export`, public vars, private vars, `@onready`, built-in callbacks, public methods, private methods.
- One responsibility per script. A function over ~40 lines or a file over ~400 lines is a signal to split, not a hard rule.
- `class_name` only for types referenced from other scripts.
- Node references use `@onready` with scene-unique names (`%HeatHud`), never long `get_node` paths.
- Connect signals in code, not in the editor, so connections are searchable and reviewable in diffs.
- No magic numbers. Balance values live in `data/` (section 16.2); other fixed values are named constants.
- No dead or commented-out code. Git keeps history.

**Comments**

- Explain *why*, not *what*. One line where possible.
- Public simulation methods get a `##` doc comment stating units (milli-units, per minute, per tick) and what the result means.
- Every deliberate shortcut gets `# shortcut: <limit>, <when to upgrade>`.

**Errors**

- Simulation commands never crash on bad input; they return `rejected` with a reason.
- `push_error()` for states that should be impossible, so they show up in logs and tests.
- **`assert()` only for programmer errors, never for validation or anything with side effects.** Asserts are stripped from release exports, so code inside them does not run for players.

**Tests**

- Every simulation class has GUT tests. Test names describe behavior: `test_deposit_rejected_when_storage_full`.
- A fixed bug gets a test that would have caught it.

**Commits**

- Small and focused, prefixed with the phase: `P2: enforce backpack capacity`.
- Never commit generated `.godot/` files, build output, or secrets.

### 17.2 Security

Frostline is a single-player offline game, so the threat model is small: untrusted files on the player's machine, the supply chain, and the repository. Spend effort there and nowhere else.

**Untrusted files (saves, settings, future mods)**

- Load player-writable files only as JSON (section 5.3). Never call `load()` / `ResourceLoader` on a file from `user://` or any path the player controls — Godot resources can carry scripts that execute on load.
- Validate every loaded file before use (section 5.3). Reject unknown versions, wrong types, out-of-range values and dangling IDs.
- Enforce size limits before parsing (e.g. reject a save over 10 MB) so a corrupt or malicious file cannot exhaust memory.
- Never build file paths from file contents or user text. Save slots are fixed names (`slot_1.json`) under `user://saves/`; reject any path containing `..`, separators or drive letters.
- Never pass data from files into `Expression`, `OS.execute`, `OS.shell_open`, `str_to_var` with objects allowed, or dynamic `load()` / `call()` by name.

**Explicit non-goals**

- No anti-cheat, save encryption, obfuscation or DRM. Players editing their own single-player saves is acceptable. Save validation exists to prevent crashes and code execution, not cheating.
- No online features, so no accounts, authentication or network attack surface. Adding any network feature requires a new security review first.

**Supply chain**

- Only the dependencies listed in section 5.4. Adding one requires a logged reason, license check and pinned version.
- Download Godot only from godotengine.org or the official GitHub releases, and verify it against the published `SHA512-SUMS.txt`. CI does the same.
- Update GUT or Godot only deliberately (section 5.2), reviewing the release notes.

**Repository and CI**

- No secrets in the repository: no API keys, tokens, Steam credentials or signing keys. `.gitignore` covers `.env`, `*.keystore`, `export_credentials.cfg` and `*.pem`.
- Export presets that contain credentials stay out of Git; commit a credential-free template instead.
- GitHub Actions: pin every third-party action to a full commit SHA, set workflow `permissions: contents: read`, and never run workflows with secrets on pull requests from forks.
- Enable GitHub secret scanning and Dependabot alerts on the repository.

**Privacy**

- No telemetry leaves the machine (section 15). Local logs and simulation reports contain no personal data beyond what the OS puts in file paths.
- Crash or log files the player might share must not include their username or full home path; log paths relative to `user://`.

## 18. Development phases

Follow these strictly. Split any phase that grows too large into subphases with their own acceptance criteria.

**Build order (revised 2026-12-06).** Phase numbers stay as names; they are built in this order: 1-6, 7 (slice), 8A-8C, **8D readability pass**, **7 gate** (deferred to here), 9, 10, **13A** (art direction, done), **Progression update P1-P6** (moved here 2026-12-06 by the user: playtesters found too many input alternatives on screen and nothing meaningful to do after about 10 minutes; progression must work before heavy visual polish), **13B-13G** (the rest of the Immersion update, on the expanded Region 1), 12 (what P5 does not take), 11, **Region 1 completion** (final polish pass; most of its content is in P3-P6), **external demo testing** (longer-term engagement), 15, 14. Reason: validate the combined loop with players before more systems; exploration gives automation a purpose; the cold is the antagonist, wildlife only if it improves the core loop. Every mechanic must strengthen the frost line loop: warmth is territory, territory is opportunity, opportunity creates new responsibilities.

### PHASE 1 — Technical foundation

- Godot project (Godot 4.7.2, Mobile renderer, untyped declarations as errors).
- Git repository with `.gitignore`, `.gitattributes` and Git LFS, configured before any binary asset is committed.
- `docs/SETUP.md` with exact, pinned installation steps (section 5.4).
- Folder structure and layer rules from section 16, including the `Sim` autoload with an empty fixed tick.
- GUT 9.7.1 installed, one passing test, and the `sim/` architecture check.
- Placeholder snowy terrain, controllable character.
- Keyboard and gamepad movement through an input abstraction that outputs a movement vector.
- Isometric camera, collision, directional lighting.
- Placeholder trees and rocks.
- Initial documentation, including AGENTS.md.

Acceptance: launches; smooth movement with keyboard and gamepad; camera follows; collision works; tests pass headless from the command line; no recurring runtime errors; structure ready for expansion.

**Phase 1B — CI.** Once Phase 1 passes locally: GitHub Actions workflow per section 5.4. Acceptance: a push runs headless import, compile check, GUT tests and the architecture check on the pinned Godot version, and a deliberately broken test makes CI fail.

Do not implement economy, workers, weather or construction.

### PHASE 2 — Resource gathering and core feel

- Interactive trees and stone; forage nodes.
- Automatic proximity gathering with cooldowns.
- Inventory with backpack capacity; visible stacking.
- Deposit point; centralized transactions; resource regeneration; minimal HUD.
- **Feel pass:** pickup pop/squash on collected items, stack animation, placeholder sounds for chop/pickup/deposit, small camera or controller feedback on deposit.

Acceptance: gather, carry and deposit work; limits enforced; no duplication; full inventory is clearly communicated; **gathering already feels good with placeholder art.**

### PHASE 3 — Construction and first steps

- Construction sites with incremental delivery and visible progress.
- Campfire, basic shelter, storage expansion.
- Cost configuration; simple tutorial objectives.

Acceptance: player can establish a functioning campsite; transactions reliable; early pacing matches targets.

### PHASE 4 — Personal survival

- Health, warmth, cold exposure, heated zones, shelter recovery.
- Death, resource cache at death site, respawn.
- Clothing insulation modifiers; survival HUD; critical warmth warnings.

Acceptance: leaving heat is a real decision; warmth recovers; death has consequences without resetting progress; death cannot transport resources; the start area is always recoverable.

### PHASE 5A — Heat network and calculations

- Geothermal spring and station.
- Heat relays with radius-based upkeep.
- Building heat requirements, fuel heating, capacity limits, supply/demand, priority rules.
- Frost line computed as data (union of heat radii, one zone per relay), shown with a simple debug outline.
- Heat HUD: demand, output, wood/min, fuel time remaining, unheated buildings.

Acceptance: heat calculations correct and covered by automated tests; capacity limits respected; geothermal reduces wood dependence; fuel use matches actual output; priority rules decide which zones go unheated first.

### PHASE 5B — Frost line visuals and thaw rewards

- Visible thaw and refreeze at the frost line (placeholder shader or decals are fine).
- Gradual, reversible zone refreezing when heat is insufficient; buildings in refrozen zones pause.
- Movement multipliers for snow, thawed ground and paths.
- Buried caches revealed on first thaw.

Acceptance: the frost line is readable at a glance; **expanding it is visibly rewarding**; refreezing is gradual and reversible; thawed ground measurably shortens round trips.

### PHASE 6 — Weather and Cold Surges

- Weather states, snowfall intensity, visibility, weather-dependent warmth loss.
- Cold Surge warning, countdown, increased heat demand, refreezing, chilled state, recovery.

Acceptance: surges create real preparation pressure; effects are clearly communicated; prepared players survive reliably; unprepared players recover.

### PHASE 7 — Vertical slice and playtest gate

- Lightweight headless simulation and debug overlay (section 15, step 1).
- Automated transaction tests and the balance sanity checks marked Phase 7 or earlier.
- Tune Region 1 from game start through the end of the first Cold Surge (~13 minutes), manual play only. Survivor and worker milestones are excluded from this phase.
- Smoke-test an Android export if the toolchain is available; report if not.
- Write a short playtest script and checklist in docs/.

**Gate:** the manual-only slice — start through the end of the first Cold Surge — is fun. It is not expected to stay fun indefinitely without automation; that is Phase 8's job. Questions to answer with real playtesters:
- Did they understand the frost line without being told?
- Did thawing new ground feel rewarding?
- Did the Cold Surge warning cause them to prepare?
- Was any stretch boring?

Do not start Phase 8 until the gate passes. If it fails, fix the core loop instead of adding content.

### PHASE 8 — Survivors and worker automation

- Discoverable survivors; population and housing capacity.
- Professions; lumber camp; fishing station; food consumption.
- Task scheduling, navigation, physical transport.
- Productivity modifiers; workers react to cold and Cold Surges.

Acceptance: workers physically gather and deliver; automation reduces repetitive labor; food consumption follows population rules; production is never counted twice.

### PHASE 8D — Readability pass (before the gate)

Gameplay readability, not polish: resource icons (HUD, plot labels, backpack vs storage), worker status indicators, clear building requirements, objective guidance, production and demand feedback, interaction discoverability. (The development-only quick save/load moved to Phase 10 on 2026-12-06: loading needs the game layer to rebuild from saved state.)

Acceptance: a new player can tell backpack from storage, what each worker is doing and why one is not working, and what to do next, without being told.

### PHASE 9 — Full economy simulation

Section 15, step 2. Establish benchmarks before adding more automation or content.

Acceptance: state stays consistent across all scenarios; no negatives or duplication; milestones achievable for casual and efficient archetypes; balance parameters editable in one place.

### PHASE 10 — Persistence and reliability

- Versioned save system built on each system's `to_save_data` / `load_save_data`.
- Autosave, manual save/load.
- Atomic save-file replacement; basic corruption recovery (keep the previous valid save).

Acceptance: save/load preserves all gameplay state including frost line, weather timers and workers; no duplicated resources or entities; no noticeable hitch; interrupted writes never destroy the last valid save.

### PROGRESSION UPDATE — P1 to P6 (before 13B-13G)

Playtests after the QOL update (FB-19, FB-20): prompts list several devices' controls at once, and players run out of meaningful things to do within about 10 minutes. Both are fixed before heavy visual polish. Simulation architecture, resource ledger, heat network, worker systems and versioned saves stay. One phase at a time, approval after each.

**P1 — Input prompt simplification (with the minimalist HUD).** One central input prompt system: detects the active device (keyboard and mouse, gamepad; touch is a hook for Phase 14), shows exactly one binding per action for it (keyboard: "E Inspect", "Hold E Build", "LMB Chop", "Tab Backpack", "H Heat overlay"; gamepad: "A Inspect", "Hold A Build", "RT Chop", "Y Backpack"), never several devices at once, no secondary bindings in normal play, reads the actual bindings from the InputMap (so custom bindings show), keycap and controller button icons, and a dead zone and threshold so stick drift does not flip the device. Used by the HUD, gathering, construction, storage, inventory, tips, building inspection, survivors, caches, equipment and future menus. Redundant instructions and object descriptions go. Takes over 13E's HUD target (one objective with the next action, one prompt, one home per piece of information, tips with input glyphs); 13E keeps the backpack slot grid, the settlement overview, UI scale and the settings file. Acceptance: never two devices' bindings at once; HUD text clearly reduced; players can tell what they can interact with.

**P2 — Investigate early progression dead ends.** Before adding content, reproduce "nothing left to do after 10 minutes" with fresh-game headless scenarios: efficient, casual, aggressive expansion, nearby-node exhaustion, automation first, heating neglected, all construction done early. Inspect node depletion and regeneration, accessible quantities and distribution, construction dependencies, plot unlock requirements, Cold Surge gates, heating coverage, recruitment, automation, map boundaries, unreachable resources, backpack and storage limits, objective recommendations. Record every period with no achievable meaningful objective, its cause and length, and classify the problem (exhaustion, gating, missing content, unclear guidance, or a mix). No fix by higher prices or arbitrary regeneration. Acceptance: a written diagnosis with measurements that P3-P6 are planned against.

**P3 — Region 1 expansion.** Connected, recognisable areas adapted to the current layout, for example the starting campsite, a northern forest, the frozen lake, an abandoned logging outpost, a mountain research outpost and a mountain pass. Each area has a distinct purpose (renewable resources, survivors, buried supplies, blueprints, building capabilities, abandoned infrastructure, heating opportunities, shortcuts), visible landmarks and discoverable routes instead of text markers; not a bigger map with more of the same trees. Landmarks use the approved art direction (docs/ART_DIRECTION.md) where assets exist. This changes the layout, so it is a balance change: balance report and physics playthrough rerun and recorded in ECONOMY.md; existing entity ids kept where practical (new ids after the existing spawn order), otherwise a save version bump with a tested migration. Acceptance: exploring reveals new opportunities; renewable resources stay reachable.

**P4 — Continuous progression.** Several concurrent goals after the tutorial (expand heating, rescue, improve production, find supplies, restore a structure, upgrade equipment, improve storage, prepare for a Cold Surge, open a resource area); no strictly linear chain that leaves the player waiting. Review the Cold Surge gates (outposts and the fishing station open after the first surge) and the geothermal timing; any timed gate that stays has other meaningful activities before it opens. Automation frees the player to explore and improve, it does not remove reasons to play. Acceptance: meaningful alternatives while waiting for major events; no early dead ends.

**P5 — Workshop and equipment (brought forward from Phase 12).** A workshop and a limited first equipment line: reinforced axe, improved pickaxe, larger backpack, warmer clothing, portable heating, basic transport sled. Each noticeably improves what the player can do and opens opportunities that were too slow, too far or too dangerous. Costs, acquisition times and payback evaluated with the economy simulation. No advanced tools or vehicles yet. Acceptance: every upgrade changes play, not only numbers.

**P6 — Progression balance and playtest.** Target: a 45-60 minute first Region 1 experience with discoveries, upgrades, construction and survival decisions (a content target, not a minimum time), never stretched by grind, prices, waiting, scarcity, slow regeneration or chores. Measure milestone spacing, time with no achievable objective, time waiting for unlocks, depletion and recovery, exploration, upgrade timing, repetitive gathering, worker utilisation, deaths and recovery, voluntary play after the first Cold Surge. The headless reports get a progression-bottleneck warning that tells technical softlocks apart from stretches where something useful exists but is not apparent. Automated scenarios and independent human playtests. Acceptance (whole update): no multiple input alternatives; clearly less HUD text; players know what they can interact with; renewable resources reachable; no early dead ends; alternatives while waiting; expansion reveals opportunities; automation makes time for exploration; Region 1 clearly more engaging than the current 10 minutes.

### PHASE 11 — Wildlife and defense

Wolves, wildlife navigation, telegraphed aggression and retreat, danger detection for player and workers, watchtowers and deterrents.

Acceptance: wildlife adds risk outside the frost line; threats are readable; settlements can be defended; combat never dominates the management loop.

### PHASE 12 — Exploration and equipment

Additional territory, abandoned structures, better tools, backpack upgrades, clothing tiers, transport sleds, technology unlocks, region-specific conditions.

Since 2026-12-06: Region 1's new areas and abandoned structures are P3, and the workshop with the first equipment line (tools, backpack, clothing, portable heat, sled) is P5. Phase 12 keeps territory beyond Region 1, region-specific conditions, advanced tools and vehicles, and further technology unlocks.

Acceptance: new territory rewards exploration; equipment changes how far and how long the player can go; early resources stay relevant; progression adds new play, not just higher costs.

### PHASE 13 — Visual polish and game feel

Since 2026-12-06 this is the Immersion update, 13A-13G (ROADMAP.md, docs/ART_DIRECTION.md). 13A is done; 13B-13G follow P6 and cover the expanded Region 1, so the art pass is not done twice; 13E's HUD target moved into P1. Replace placeholders with original or licensed assets. Improve animations, chopping, stacking, construction, snow particles, footprints, frost line thaw/refreeze visuals, lighting, steam, sound, ambience, music, UI animation, camera and environmental storytelling. Never sacrifice performance for detail.

### PHASE 14 — Mobile adaptation and optimization (conditional)

Start only after the PC version is in Early Access or released (section 5.1).

Touch controls, virtual joystick, responsive HUD, graphics settings, batching, pooling where it helps, navigation performance, reduced simulation for distant entities, mobile rendering optimizations. Profile before optimizing. Test on real hardware when available.

### PHASE 15 — Content expansion

Only after Region 1 is complete and enjoyable. Prototype each region's new mechanic (section 8) before building the region. Use telemetry and real playtests to balance. Never add content to compensate for a weak core loop.

## 19. Testing requirements

After every phase:

1. Verify the project launches.
2. Run all relevant automated tests.
3. Check Godot errors and warnings.
4. Verify previously implemented features still work.
5. Test edge cases.
6. Review architecture and performance implications.
7. Update documentation.

Edge cases: empty/full inventory, full storage, simultaneous transactions, repeated interactions, interrupted gathering, construction cancellation, shortages, worker navigation failures, death during interactions, death cache replacement, frost line refreeze during construction, save/load consistency.

Never claim a test passed unless it ran successfully. If Godot or a test cannot run in the environment, say so explicitly.

## 20. Development workflow

Before each phase:

- Read AGENTS.md, GAME_DESIGN.md, ROADMAP.md, and ECONOMY.md when relevant.
- Inspect existing files and dependencies.
- State the acceptance criteria and a concise plan.

During:

- Change only what the phase requires; preserve working features.
- Small, understandable changes; no unrelated refactoring; no speculative features.
- Test incrementally.
- Do not overwrite unrelated user changes.
- Do not download unknown dependencies or run untrusted scripts.

After:

- Report completed functionality, files changed, actual test results, manual test steps, known bugs, and technical decisions.
- Update ROADMAP.md and DEVELOPMENT_LOG.md.
- Commit with Git if permitted, without unrelated changes.
- Recommend the next phase, then **stop and wait for explicit approval.**

Do not rewrite the codebase to work around context limits. The project documentation is the source of truth across sessions.

## 21. Quality priorities

1. Functional gameplay.
2. Responsive controls.
3. Satisfying gathering.
4. A frost line that is readable and rewarding to push.
5. Meaningful survival decisions.
6. Economic balance.
7. Reliable architecture.
8. Performance.
9. Visual polish.
10. Additional content.

The goal is a small game that is genuinely enjoyable, then expanded without losing quality.

## 22. Initial instruction

Inspect the development environment and project directory. Check whether Godot 4.7.2, GUT 9.7.1, Git and Git LFS are available, and explain any missing prerequisites. Do not download or install anything yourself. Do not start Phase 1 until the required tools are available.

Create the initial documentation — AGENTS.md, GAME_DESIGN.md, ROADMAP.md, ECONOMY.md, ASSETS.md, DEVELOPMENT_LOG.md, README.md — so future sessions can understand the project without this conversation.

Then implement **PHASE 1 ONLY**, with simple placeholder geometry.

Finish with a concise report, testing instructions and any blockers.

Begin.
