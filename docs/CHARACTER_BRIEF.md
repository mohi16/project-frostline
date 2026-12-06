# Character visual overhaul — brief

Replaces the capsule figures (player, workers, survivors) with one shared, readable low-poly survivor character. Visual only: no gameplay, balance or input changes.

The spec, AGENTS.md and the layer rules win on any conflict.

## 0. When and how

- **Start after the QOL-G playtest results are recorded** in docs/FEEDBACK_REGISTER.md, so that playtest measures the QOL changes alone.
- One branch per subphase (`char-a`, `char-b`, `char-c`). Each stops for the user's visual approval before merging.
- Every subphase delivers rendered screenshots before merge. Rendering opens a window, so ask first (AGENTS.md).

## 1. Goal

At the normal gameplay camera, every figure immediately reads as a human winter survivor, and the player is distinguishable from settlers at a glance. Today all three are capsules: `game/player/player.tscn` (r 0.4, h 1.7), `game/workers/worker.tscn` (r 0.3, h 1.45), `game/world/survivor_spot.tscn` (r 0.32, h 1.5).

## 2. Design

**One body, three variants**, sharing one skeleton, one animation library and one texture atlas:

| Variant | Look | Must read as |
|---|---|---|
| Player | Muted burnt-orange/ochre jacket, fur-lined hood, dark trousers, brown leather straps and gloves, charcoal boots, backpack | "Me" — warmest, highest-contrast figure on screen |
| Worker | Same body, muted jacket colour per profession (e.g. teal-grey lumberjack, slate-blue fisher), profession tool | A settler with a job |
| Survivor (not yet rescued) | Worn grey layers, scarf, frost on shoulders, hunched idle | Someone who needs help |

- Slightly exaggerated proportions (larger head, hands and boots) for readability from the isometric camera.
- The silhouette must read from hood + backpack alone: test with the model filled black.
- The player must stay distinguishable against snow, thawed ground, buildings, forest, night lighting and Cold Surge fog. Use colour value contrast first, then a subtle blob shadow under the feet if the real shadow is unreadable.
- No nameplates or new HUD text.

## 3. Asset source — decide in Character A, step 1

Present these options to the user with a screenshot or link each, and let the user choose. Do not download anything yourself; the user downloads the chosen source and puts it in the repo.

| Option | Notes |
|---|---|
| **CC0 rigged low-poly character pack with an animation library** (e.g. Quaternius, KayKit) | Realistic for this project. Frostline identity comes from recolouring, hood, backpack and tools. Verify the CC0 licence on the official download page. |
| **Custom model in Blender** | Best identity, most time. Blender is not installed yet. |

Rules:

- **No AI 3D generators or paid asset services.** Paid services are excluded by the spec, licences are often unclear, and generated rigs and topology are poor.
- **No procedurally assembled primitives** (spheres, cylinders, boxes) as the final character.
- Record every external asset in ASSETS.md: name, author, source URL, licence, download date, and what was changed.
- glTF 2.0 (`.glb`), committed through Git LFS.

## 4. Technical rules

**Layers**

- The character visual is **presentation**. It reads state and never changes it. Animations never award resources, never trigger interactions and never delay gameplay.
- Collision shapes stay exactly as they are. The visual is a child node, separate from the collider.

**What drives the visual** (read-only):

| Visual | Source |
|---|---|
| Walk/idle blend and playback speed | The body's actual horizontal velocity — never the input |
| Facing | Velocity direction, or the interaction/harvest target while interacting; smoothed rotation |
| Tool in hand and swing | `HarvestComponent` state (tool in use, strike) |
| Carry / deposit pose | Inventory contents and the active interaction |
| Shivering | Exposed and warmth ≤ `Balance.warmth_critical` (25), the same condition the HUD and `presentation/vfx/feedback.gd` use |
| Death | `Simulation.survival.died` |

**No foot sliding.** Movement speed changes with terrain and weather (`Simulation.movement_multiplier`: 0.8 snow, 1.0 thawed, 1.15 path) and workers move at `worker_speed_multiplier` 0.75. Walk playback speed = actual speed ÷ the walk cycle's authored ground speed. Put that calculation in one small pure function with a unit test.

**No sprint.** The game has no run mechanic; do not add one.

**Death and respawn** stay presentation only. Today respawn is instant: on `died` the player body moves straight to the respawn point (`game/player/player.gd` `_on_died`). Keep that. The death animation plays on a short-lived, presentation-only copy of the figure left at the death spot; the real player appears at the respawn point with a rise or fade-in. Do not add a respawn delay.

**Attachments** via `BoneAttachment3D`: right hand (tool), back (backpack and load), head (hood/hat variant). Document the attachment names so later equipment (Phase 12) can swap items without replacing the model. No clothing-swap system yet.

**Carried load stays countable.** Replace the abstract stack (`presentation/vfx/backpack_stack.gd`, the stack in `game/workers/worker_visual.gd`) with resource-shaped pieces on the backpack: log bundles for wood, a sack or strapped stones for stone, a pouch or crate for food. Fill level must be readable at a glance with a 24-slot backpack, e.g. one visible piece per 3 units. Capped size: a full pack may extend the silhouette by at most about half the body's width.

**Budgets** (Mobile renderer):

- About 5,000 triangles per character including attachments.
- One atlas material per character; at most 3 draw calls per character.
- With 50 workers on screen: the existing tick and step guards still pass (tick < 2 ms, worker step < 4 ms), and frame rate and draw calls are measured with `tools/perf_probe.tscn` and recorded. Ask before opening its window.
- Off-screen or distant figures may lower their animation update rate.

## 5. Subphases

### Character A — Model, variants and readability

1. Present the asset source options (section 3); the user chooses.
2. Build the shared character with player, worker and survivor variants in a static or idle pose, with attachment points.
3. Replace the capsule meshes in all three scenes. Colliders unchanged.
4. Blob shadow if needed for readability.

Screenshots: the gameplay camera at 1280×800 on snow, thawed ground, near buildings, in forest, at night and in a Cold Surge; one close-up per variant; one silhouette (filled black) and one greyscale image of the player among settlers.

Acceptance:

- Each variant reads as a human at gameplay distance, including in greyscale.
- The player is distinguishable from settlers at a glance.
- Budgets met; 50-worker measurement recorded.
- All existing tests pass; CI green.

**Stop for visual approval.**

### Character B — Animation

- Player: idle (breathing), walk (speed-matched), turn, chop, mine, pick up, deliver/hold interaction, shiver, death and respawn.
- Workers: idle, walk (speed-matched), chop, fish, carry, idle-sheltering during Cold Surges.
- Survivors: hunched cold idle, then the rescue transition into a settler.
- An `AnimationTree` blends idle/walk by speed; tool actions are one-shots on the upper body where possible.

Acceptance:

- No visible foot sliding on snow, thawed ground or paths, for the player and workers.
- Tool swings line up with the existing strike timing; harvest yields are unchanged (existing harvest tests pass).
- Respawn stays instant and unchanged (existing death tests pass).
- Short screen recordings or frame sequences for walk, chop, mine, shiver and death.
- Budgets still met.

**Stop for approval.**

### Character C — Load, tools and cold feedback

- Final carried-load visuals (section 4) for the player and workers.
- Tool visible only while it is in use; otherwise stowed on the backpack.
- Breath puffs while exposed to cold, stronger in blizzards and Cold Surges.
- Attachment points documented in AGENTS.md.

Acceptance:

- Backpack fill level is readable at gameplay distance at 0, 25%, 50% and 100%.
- Breath and shivering make cold readable without new HUD text.
- Screenshots of each.

**Stop for approval.**

## 6. Deferred to Phase 13

Footprints, snow particles at the boots, snow accumulation on clothing, clothing and equipment swap system, extra idle variations, facial animation.

## 7. Non-goals

No gameplay, balance, input or collider changes. No sprint. No new HUD text or nameplates. No AI-generated or paid assets.
