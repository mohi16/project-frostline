# Feedback issue register

Playtest feedback is the source of truth for the QOL update (see ROADMAP.md, QOL Update 1). One row per reported problem: how to reproduce it, the cause, what was done and how it was verified. Status: **open**, **fixed** (verified by a test or measurement), **planned** (phase named), **accepted** (kept as a known limitation, with the reason).

Source: playtest 1, first outside tester, 2026-12-06 (feedback relayed by the developer, three screenshots).

| ID | Feedback | Phase | Status |
|---|---|---|---|
| FB-01 | Too much text permanently on screen | QOL-D | **fixed** (compact HUD, details on H, near-only world text) |
| FB-02 | World labels overlap and become unreadable (survivor label over a relay label) | QOL-D | **fixed** (distance rules; rows only at the focus) |
| FB-03 | HUD information clipped at the right edge (heat panel cut off in screenshots) | QOL-D | **fixed** (contained, wrapping layout; layout test) |
| FB-04 | Storage functionality unclear | QOL-B, QOL-C | **fixed** (QOL-B explicit, QOL-C storage panel) |
| FB-05 | Players do not know how to get stored resources back | QOL-C | **fixed** (storage panel: take 1/5/all) |
| FB-06 | Backpack capacity too small (12) | QOL-C | **changed** to 24 (provisional; shelter 30/10 keeps pacing) |
| FB-07 | Storage deposit sound repeats endlessly while nothing is transferred | QOL-A | **fixed** |
| FB-08 | Fuel delivery not explained (fires burn wood from storage) | QOL-F | **fixed** (fuel tip with live endurance) |
| FB-09 | Supply cache shows quantities but "isn't really working" / "can't place anything there" | QOL-A | **fixed** (feedback); interaction in QOL-B |
| FB-10 | Survivors move strangely; unclear what they do | QOL-A (movement), QOL-E (tasks) | **fixed** (QOL-A movement, QOL-E labels and overview) |
| FB-11 | Accidental deliveries when walking past buildings | QOL-B | **fixed** (QOL-B) |
| FB-12 | Backpack full of unwanted resources (e.g. only food) is hard to get rid of | QOL-C | **fixed** (deposit, drop, take what plots need) |
| FB-13 | Buildings hard to identify | QOL-E | **fixed** (distinct silhouettes; inspect from QOL-B) |
| FB-14 | Players walk around hoping to trigger interactions | QOL-B | **fixed** (QOL-B: highlight + prompt) |
| FB-15 | No plan "now I need more of this"; no intermediate objectives | QOL-F | **fixed** (sub-objectives with quantities and priority, objective marker, tips) |
| FB-16 | Worker tasks and responsibilities unclear | QOL-E | **fixed** (settlers overview, assignment, visible work) |
| FB-17 | Storage panel looks like a database form: 18 transfer buttons, default Godot widgets | QOL-H | **fixed** (two inventories, click to transfer, Frostline theme) |
| FB-18 | Fuel tip says "0 wood stored - lasts many min" when storage has no wood | fix-fuel-endurance | **fixed** (endurance reads 0 when a fire is out; regression tests) |
| FB-19 | Input prompts show several alternative controls at once (keyboard, mouse and gamepad) | P1 | **fixed** (one glyph per action for the active device; tests); playtest check pending |
| FB-20 | After about 10 minutes there is nothing meaningful left to do and no further resource areas | P2 (cause found), P3-P6 (fix) | **open**, critical; cause: little content plus a timed first-surge gate (docs/PROGRESSION_REPORT.md) |

## Details

### FB-07 Endless deposit sound (fixed, QOL-A)

**Reproduce:** campfire and shelter built, an open plot still needing wood, storage wood exactly at the fuel reserve (10), player standing at the storage depot carrying wood the plot needs. Before the fix: a deposit sound every tick, nothing visibly moves.

**Cause (two parts):**
1. The fires burn a few thousandths of a unit from storage every tick. The storage step topped the fuel reserve up by exactly that sliver from the backpack: a real, positive transfer (so the feedback played) of an invisible amount, every tick.
2. Moving whole units instead exposed a ping-pong: the one-unit top-up left storage a little above the reserve, the "hand out what plots need" rule gave that spare straight back to the player, the fire burned a sliver, and the top-up repeated (measured: 200 deposits in 30 s).

**Fix:** `InteractionComponent._storage_one`: fuel top-ups move whole units; storage hands out a resource only when at least one whole unit sits above the fuel reserve. Feedback was already correct: the ledger emits `transferred` only for accepted amounts above zero, and sounds, punches and depot squash react only to that signal.

**Verified:** `tests/game/test_interaction_bugs.gd`: whole-unit top-ups, no pickups (no ping-pong), at most 2 deposits in 30 s; no transfer with an empty backpack; full storage takes nothing and a refused transfer emits nothing. The first test failed before the fix (2-3 milli-unit deposits per tick), then again on the ping-pong (200 deposits), and passes now.

### FB-09 Supply cache "not working" (fixed as far as feedback goes, QOL-A)

**Reproduce:** reach a revealed cache with a nearly full backpack: some units move, then nothing, and the crate still lists its contents (the screenshot's "food 1, stone 4, wood 6" is a 13-unit cache after two food filled the pack).

**Cause:** not a functional bug. Pickup works and is partial by design (`tests/game/test_frost_line.gd` and the new partial test): it stops when the backpack is full, or when storage has no room for that resource and no plot needs it (no-softlock rule). Nothing said so, and the crate with a list of resources read like a container to put things into.

**Fix:** the cache label says it is loot ("walk up to take it"), and within 4 m shows the backpack's fill, or "Backpack full (12/12) - unload at storage, then come back", or that storage has no room. `InteractionComponent.can_take_from_cache` exposes the same rule the pickup uses.

**Verified:** `test_interaction_bugs.gd`: a full backpack takes nothing, loses nothing and the label says "Backpack full"; a partial pickup keeps the rest in the cache and says why it stopped. Intentional collection (press to take) is QOL-B.

### FB-10 Survivors moving strangely (movement fixed, QOL-A)

**Reproduce (headless trace, frame by frame, 60 s):** an idle rescued settler spent 1136 of 3600 frames within 1.3 m of the shelter's centre, i.e. walking through its walls; when the settler got a job, the figure vanished at the shelter and the worker appeared at the lumber camp about 15 m away. No frame-to-frame jumps and no worker jitter were found.

**Cause:** `settler_figures.gd` picked wander targets 0.8-2.6 m from the shelter's centre and walked straight lines between them; `TaskScheduler` spawned a new worker at its workplace.

**Fix:** idle settlers wander on a ring 2.6-3.4 m around the shelter, stepping at most 0.9 rad along it, so every straight walk stays outside the walls; they arrive from the side they come from. A new worker starts beside its home shelter, on the side facing the workplace, and walks to work.

**Verified:** `tests/game/test_settler_movement.gd`: over 60 s an idle settler never comes within 2.2 m of the shelter's centre (trace after the fix: 0 frames); a new worker appears beside the shelter, not at the camp, and walks off. What settlers are doing (labels, worker overview) is QOL-E.

### FB-11 / FB-14 Accidental deliveries; walking around hoping to trigger something (fixed, QOL-B)

**Cause:** every interaction ran automatically by proximity (spec 7 as written then), so walking past a plot or storage moved resources, and nothing showed what could be done where.

**Fix:** interactions need the interact input (E / gamepad A) on one highlighted target: a ring on the ground (warm when E does something, grey when it only informs) and a prompt at the bottom of the screen naming it ("[E / (A)] Hold to deliver to Campfire", "Campfire needs wood - you carry none of it", "[E / (A)] Inspect Basic Shelter"). Holding delivers and releasing stops; a held interaction is locked to its target and never switches without a new press. Loose pickups and foraging stay automatic. Spec section 7 revised.

**Verified:** `tests/game/test_intentional_interaction.gd`: walking up to a plot or storage moves nothing; hold delivers and release stops; no silent switch from a finished plot to storage while still held; info prompt for a plot the player carries nothing for; inspecting; E and gamepad A bound. Manual check pending (needs a window).

### FB-01 / FB-02 / FB-03 Too much text, overlapping labels, clipped HUD (fixed, QOL-D)

**Cause:** the HUD was a column of developer lines (storage with flow rates, backpack contents, population, heat with fuel and demand) placed by fixed pixel offsets; the heat panel had a fixed width its text ran past (clipped at the right edge); the bottom-centre texts had fixed offsets and could cover each other; every plot, survivor and cache showed its full text from any distance.

**Fix:** a compact permanent HUD (top bar: storage, heat used/capacity, settlers, backpack; weather; objective; alerts only while they apply, the most urgent heat problem as one line), warmth and health bottom left, and one bottom-centre column that stacks toast, warning, inspected-building info, plot details and the prompt. Fuel, demand, shortages, population and net flows moved to a details panel shown with the heating overlay (H). All labels wrap inside containers. The fires' warm circles and new coverage rings / relay links show only with H. World text shows near the player only (plot names 14 m, material rows at 5 m or when highlighted, frozen warnings 20 m, survivors and caches 8 m, worker status 10 m).

**Verified:** `tests/game/test_hud_layout.gd`: at the logical sizes 1280x800 (16:10, Steam Deck), 1422x800 (all 16:9 windows: 1280x720, 1920x1080, 2560x1440) and 1280x1024, with every HUD element showing at once, nothing leaves the screen and the top column, details panel, survival column and bottom column never overlap; the permanent HUD is one top bar line at 1280 without rates; H toggles details and overlay; distant plots show no text. Manual check of the rendered look still needed (a window).

### FB-10 / FB-13 / FB-16 What settlers do; which building is which (fixed, QOL-E)

**Cause:** settlers were assigned automatically with nothing to see or change it; idle settlers wandered with no reason given; lumber camp, fishing station and storage expansion were one identical model (planks, crates, canopy).

**Fix:** the Tab panel lists every settler: name (Settler 1, 2... in join order), job and workplace, current activity (gathering, bringing wood to storage, delivering, fishing, returning to / sheltering from the surge, waiting for storage space, hungry, too cold), load, or why they are idle; buttons put a settler to work at any workplace with a free slot or take them off work (`Workforce.assign` / `unassign`: the load goes to storage first, refused if it does not fit; a settler taken off work is not auto-assigned again; saved). Idle settlers stand by the shelter with a label saying why. Workers hold their profession's tool and swing it while working, and bob while walking. Buildings get distinct placeholder silhouettes on completion: log pile, chopping block and axe (lumber camp), fish drying rack, barrel and ice drill (fishing station), barrels and sacks (storage expansion, storage depot), door and window (shelter), pipes (geothermal).

**Verified:** `tests/game/test_settlers_and_buildings.gd` (6). Manual check of the look still needed (a window).

### FB-08 / FB-15 Fuel not explained; no plan for what comes next (fixed, QOL-F)

**Cause:** the objective was one line ("Goal: build the shelter") with no quantities or order; nothing said that fires burn wood from storage (only an alert once the fires were out); mechanics were explained nowhere in the game.

**Fix:** the objective lists sub-objectives with quantities: per material delivered of total, carried, spare in storage above the fuel reserve, still to gather, and the next priority ("Next: gather 10 stone (you have enough wood)", or "bring it to the plot"); a plot not open yet says what opens it; rescue lists thawing, a free bed and stored food; the surge lists stored wood and enough heat (`game/ui/objectives.gd`). O / d-pad up shows a light column on the objective's place (also for 8 s when a goal starts); off screen, an arrow at the screen edge points to it with the distance (`presentation/vfx/objective_marker.gd`). Eleven short tips (`game/ui/tips.gd`) show once, when they first matter, one at a time (urgent ones first), and close when the player does the thing or presses X: gathering, delivering, opening storage, putting in, taking out, fuel, heat coverage, supply caches, rescuing, settlers at work, the Cold Surge. The fuel tip says fires burn wood from storage, not the backpack, shows the stored wood and how long it lasts, and stays until the player stores wood.

**Verified:** `tests/game/test_objectives_and_tips.gd` (5): quantities and "stone is the remaining priority"; what opens a closed plot; highlight on a new goal and on O, arrow when off screen; tips close when done or dismissed and do not return; the fuel tip shows endurance and closes only after the player stores wood. `test_hud_layout.gd` now also shows the objective lines and a tip at every logical size. Manual check needed (a window); tips are not saved yet (no game save before Phase 10).

### FB-17 Storage panel looks like a business application (fixed, QOL-H)

Source: the user's review of the QOL-C panel during the QOL-G playtest. Fix: two inventories side by side (settlement storage, backpack) built from resource cards with large low-poly icons and quantities; a click moves the shared amount (1 / 5 / All) to the other side, Shift-click moves all, a card can be dragged onto the other column; unavailable cards are dimmed with the reason as a tooltip. One "Deposit everything". The fuel reserve sits in a compact fuel row; "Take anyway" appears only after a refused attempt. "Take what open plots need" became a strip that shows only while open plots need something storage can spare. Styled by the reusable `assets/ui/frostline_theme.tres`. Ledger, validation, capacity and reserve rules unchanged.

### FB-18 Fuel endurance shows "many minutes" with no fuel (fixed, fix-fuel-endurance)

Source: the user's report before the Immersion update.

**Reproduce:** campfire built, storage wood used up (or never stored). The fuel tip reads "0 wood stored - lasts many min"; the storage panel fuel row shows no endurance at all.

**Cause:** `HeatNetwork.fuel_minutes_left` divided stored fuel by the current burn rate and returned INF ("nothing burns") when the rate was zero. A fire with no fuel is not lit, so it burns nothing, and an empty store read as endless fuel.

**Fix:** `fuel_minutes_left` returns 0 when a finished fuel-burning source has none of its fuel in the inventory; INF still means no fire needs fuel. The tip then says "fires are out"; the H panel fuel line and the storage panel fuel row say "fires out".

**Verified:** `tests/sim/test_heat_network.gd::test_fuel_minutes_left_is_zero_when_the_fuel_ran_out` (unlit, refuelled, burned out), `tests/game/test_objectives_and_tips.gd::test_fuel_tip_says_fires_are_out_when_storage_has_no_wood`.

### FB-19 Several input alternatives in every prompt (fixed, P1)

Source: additional independent playtesting after the QOL update, relayed by the user on 2026-12-06. Prompts and tips list keyboard, mouse and gamepad bindings together (for example "hold left mouse (Space / RT)"), which adds text to every line. Plan: P1, a central input prompt system that shows one binding per action for the device in use.

### FB-20 Nothing meaningful to do after about 10 minutes (open, critical)

Source: the same playtests. Players reach a point within about 10 minutes where they feel nothing meaningful is left and no further resource areas are reachable. Cause not yet known: resource exhaustion, progression gates (for example plots that open only after the first Cold Surge), too little content, unclear guidance, or a mix. Plan: P2 reproduces it with fresh-game scenarios and records every bottleneck with its cause and length; P3-P6 fix it without more grind, higher prices or forced waiting.

FB-19 fix (P1): `InputPrompts` shows one binding per action for the device in use (keyboard and mouse or gamepad, switched on real input only), with Kenney keycap, mouse and Xbox glyphs, read from the InputMap. Every prompt, tip, objective line, the chop hint and the storage panel hint use it; no string names keys any more. Verified: `tests/game/test_input_prompts.gd` (device switching without drift, one binding per action per device, custom bindings, HUD/objective/tip never mix devices); rendered HUD frames for both devices. Still to check with players.

