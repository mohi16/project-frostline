# Game design summary

Full design: [PROJECT_FROSTLINE_SPEC.md](PROJECT_FROSTLINE_SPEC.md), sections 0–14. This file holds a short summary plus any design decisions made during development.

- **Pitch:** push the frost line back. Heat is territory; Cold Surges try to take it away.
- **Loop:** explore, gather, haul home, build, make heat, thaw ground (reveals caches), rescue survivors, automate, prepare for the Cold Surge, hold the line.
- **Player:** direct control, automatic proximity actions, physical backpack stacking. Health and warmth only.
- **Region 1 (Frozen Forest)** is the only region in scope. Regions 2–5 are hypotheses.
- **Model:** premium, PC (Steam) first. No timers, ads, or premium currency.

## Mood references

The user shared two mood references (2026-12-04): a dark, foggy low-poly snow forest at night with a lone warm campfire, and a sunlit hot spring with mineral rings from an existing game. They are general inspiration only (spec 4): cold blue dusk outside the frost line, warm fire light, faceted snowy pines, a mineral-ringed spring. Nothing is copied: all geometry and shaders are made in-project.

## Decisions log

- **Phase 3, campsite plots:** buildings go on fixed plots that open in tutorial order (campfire, then shelter, then storage expansion). Free placement waits until a building needs it.
- **Phase 3, interaction priority:** cancel > deliver > storage > gather; nearest wins within a kind.
- **Phase 3, storage serves construction:** at storage the backpack keeps and picks up what open sites need and unloads the rest.
- **Phase 3, cancel:** full refund, storage first then backpack; refused (nothing moves) if it cannot all fit.
- **Phase 3, no softlock:** the player never gathers what could not be delivered or stored.
- **Gathering redesign, tools:** trees and rocks need the tool input (hold to swing; tap in the last quarter-second of a swing for a strong hit). Forage stays automatic. Holding is never punished: timed taps are about a third faster, mashing is no faster than holding. Starting tools only (worn axe, worn pickaxe); tool progression waits for equipment (Phase 12).
- **Gathering redesign, drops:** a felled tree drops all its logs along its fall line; a rock cracks into fragments as it is mined. Pieces are picked up by walking over them (automatic, like delivery), respect backpack capacity and the no-softlock rule, and stay on the ground until collected (no decay).
- **Gathering redesign, regrowth:** a stump or rubble can be harvested again once one piece has regrown (not only when full), so nearby nodes are never locked for minutes.
- **Gathering redesign, targeting:** the tool strikes the nearest tree or rock in reach and keeps it while the tool is in use, so a neighbour never steals a swing mid-chop.
- **Phase 7D, costs:** basic shelter 24 wood / 8 stone (was 12/4) so the first warm shelter takes 2-3 min at human speed; heat relays 16 wood / 12 stone (was 20/15) so the first buried cache still arrives at 3-5 min.
- **Phase 8A, survivors in the ice:** survivors are visible as figures frozen in ice blocks beyond the frost line; thawing their ground frees them (spec 2.1 "survivor traces"), so expanding heat is also how the settlement grows.
- **Phase 8A, rescue rules:** rescue needs a free bed and 2 minutes of stored food for the grown settlement; the survivor waits otherwise and says why. The player starts eating with the first settler ("once the settlement food system exists"), so the Phase 7 slice is unchanged until someone is rescued.
- **Phase 8A, shortage:** productivity falls to 50% over 3 minutes and recovers the same way; nobody dies or leaves (no death spirals, spec 14).
- **Phase 8B, automatic jobs:** idle settlers take free worker slots on their own (join order); there is no job UI yet. A worker who cannot work (starving, workplace unheated) is a state with 0 output and stands still.
- **Phase 8B, bounds cap the modifiers:** spec 12's 0.1x-2.0x bound applies to the combined modifiers (food, chill), not to the base rate, so a slow starting worker still feels hunger and chill fully.
- **Phase 8B, third reserve fire:** the lumber camp adds 1 heat demand; a third reserve campfire (west, after storage expansion) keeps a prepared player from losing a building in the first surge.
- **Phase 8B, workers leave the player's logs:** a worker collects only logs from trees it felled, so automation never takes what the player just chopped (or the storm-felled start logs). A label over each worker says what it is doing or why it stopped.
- **QOL-C, storage is a place you use on purpose:** E at the depot opens a storage panel (take/put 1, 5, all; put everything; take what open plots need); the wood kept for the fires is shown and only taken with an explicit tick. Tab shows the backpack; unwanted resources can be dropped as pickups, never deleted. Backpack 24 (provisional), shelter 30/10 to keep the first warm shelter near 2 minutes.
- **QOL-F, guidance:** the goal shows its sub-objectives with real quantities (delivered, carried, in storage, still to gather) and the next priority; O highlights where it happens, an edge arrow points to it off screen. Eleven short tips introduce mechanics when they first matter, once each, closed by doing it or X; the fuel tip says fires burn stored wood and shows how long it lasts.
- **Phase 9A, an early second fire:** the west reserve campfire opens after the shelter (it opened with the other reserves after storage expansion). Before it, the campfire's 2 heat could not carry shelter, two relays and the lumber camp, so the first worker stood in an unheated camp half the time.
- **Phase 9A, the scripted player follows the goals:** relay before workplace, rescue as soon as a survivor can join, and keep a few minutes of food in storage. Without that the bots built an empty lumber camp first and starved their settlers, which no goal-following player does.
- **Phase 8C, fishing:** the frozen lake's ice holes work like rocks (a tool node that yields piece by piece and refills), so the fisher is the lumberjack's work loop with a rod, and the player can fish by hand: the manual way out of a food shortage. The station opens after the first Cold Surge: before it, its heat demand would cost the prepared player a building in the surge (demand 9 vs 8).
- **Phase 8C, workers and cold:** weather scales outdoor productivity (heavy snow 0.85, blizzard 0.6, Cold Surge 0.25 as spec 10 says). A worker standing beyond the frost line during a surge shelters until it ends; during a surge only thawed nodes are worked. A stopped worker first carries its load to storage, so wood or food it holds can still feed the fires and the settlement.
- **Phase 8B, navigation:** workers walk straight lines with circle detours around standing trees and rocks (deterministic, headless-safe). A navigation mesh waits until buildings or terrain block paths.
- **Gathering redesign, start:** two storm-felled logs lie next to camp in a new game: the first wood within seconds, and the first lesson that logs are collected by walking over them.
- **Phase 4, health recovery:** 1/s while not exposed and warmth > 0 (spec is silent; without it damage would be permanent).
- **Phase 4, heat without fuel:** *superseded in 5A* (the campfire burns wood; the stove stays fuel-free as the permanent warm spot).
- **Phase 4, warm shelter:** a warm shelter warms like a fire (8/s) and becomes the respawn point when used; an unheated shelter only stops warmth loss. *Since 5B "warm" means its ground is thawed.*
- **Phase 4, dropped pack:** dying empty-handed keeps the existing pack; only a death that drops something replaces it.
- **Phase 5A, plots:** geothermal station on the hot spring opens after the storage expansion; three relay plots open after geothermal (one chains off another). Phase 6B adds fixed reserve fire plots; free placement remains deferred.
- **Phase 5A, campfire needs stored wood to burn;** with no demand it burns nothing but still holds its zone while it has fuel.
- **Phase 5A, fuel before construction:** the storage step keeps a 10-wood fuel reserve once a campfire stands.
- **Phase 5B, thaw as a shrinking circle:** a zone's thawed ground is radius x thaw level, so refreezing visibly creeps in from the edge and gameplay matches what the ground shows.
- **Phase 5B, what pauses:** only finished buildings that need heat (shelter now; production buildings later). Storage keeps working, so nothing held is ever lost to a refreeze.
- **Phase 5B, roads:** an old road is revealed once and stays revealed, but is only faster while its ground is thawed; snow covers it again when it refreezes.
- **Phase 4, coats:** defined as data with the insulation bound enforced; obtaining them waits for equipment (Phase 12).
- **Phase 6A, weather transitions:** each state lists the states it may change into, so weather escalates one step at a time (clear never jumps to blizzard). Heavy snow waits until 5:00 and blizzards until 15:00, after the first Cold Surge.
- **Phase 6A, regular-weather heat demand:** heavy snow 1.2x, blizzard 1.5x (spec gives only the Cold Surge's 2.0x).
- **Phase 6A, movement and visibility:** deferred at the time; superseded by 6C below.
- **Phase 6B, surge clock:** first warning at 7:00, arrival at 10:00, end at 13:00. Regular weather's timer and RNG pause during the surge; elapsed game time continues. Afterward the interrupted state resumes. All clocks and the interrupted state are saved.
- **Phase 6B, recurrence:** repeat every 20 minutes from the previous arrival, with unchanged severity. This is a deliberate temporary rule until progression milestones exist in Phase 8.
- **Phase 6B, preparation plots:** two reserve campfires open after storage expansion; two optional outpost shelters open after their north/south relay. Completing all outposts and relays raises normal demand to 4.5, or 9 during the surge, against 8 capacity before reserves and 12 after both. The smaller campsite can hold without reserves; Phase 7 tunes the pressure and timing with humans.
- **Phase 6B, fuel:** storage protects 30 wood during warning and surge instead of the usual 10. Fuel still follows actual output. An idle campfire with stored fuel retains its radius without burning wood, preserving spec 11; no idle burn or extra source upkeep was introduced.
- **Phase 6B, chilled:** if any finished heat consumer actually freezes during the surge, record its ID and apply a two-minute 0.5 recovery productivity multiplier after the event. This is settlement state for Phase 8's workers; player movement and manual gathering do not receive that penalty. Buildings and inventories are never destroyed by the event. Equipment repair waits for equipment in Phase 12.
- **Phase 6B, recovery report:** record zones that lost thawed ground as well as buildings that froze, so losing empty territory is still reported. Empty-zone loss alone does not chill the settlement.
- **Phase 6C, atmosphere:** clear skies remove snow; ordinary snowfall keeps the dusk mood. Heavy snow, blizzards and surges increase drift, particle density and non-volumetric fog, gently lower ambient/moon light, and tint the screen edges. Transitions ease over a few seconds. No camera shake or centre-screen whiteout is added.
- **Phase 6C, particle budget:** two world-space CPU pools (350 ordinary flakes and 650 storm flakes) fade through material opacity without resizing the pools during transitions. Clear skies hide both. This preserves existing hardware compatibility; profile actual hardware in Phase 7/14.
- **Phase 6C, audio:** original filtered-noise wind loops quietly under interaction sounds. Warning, arrival and recovery have distinct procedural cues, once per actual event boundary. Wind ducks under cues. Save restoration changes the atmosphere without replaying past alerts. Sound mix requires listening.
- **Phase 6C, movement:** clear/snowfall 1.0x, heavy snow 0.95x, blizzard 0.90x, surge 0.85x, multiplied by terrain once inside Simulation. These are initial values for Phase 7 calibration; presentation never changes movement.
- **Phase 7B, geothermal after the first surge:** the station opens once the first Cold Surge has passed and costs 20 wood / 10 stone. The first surge is always a campfire-era test of fuel and capacity; geothermal is the reward for getting through it, as spec 14 paces it (10-15 min).
- **Phase 7B, relays after the shelter:** territory growth and the first buried cache come before the first surge, which gives the warning something to protect.
- **Phase 7B, check 5 baseline:** "pre-surge production" is what worked when the surge was announced.
- **Phase 6C, HUD:** always name the effective weather and state when wind slows walking. Keep surge guidance in the upper-left column; move cold warnings and discovery toasts below the play area centre so they do not cover the resource/heat panels. Weather edges render behind all HUD content.
- **P3A, Region 1 areas (2026-12-06):** six areas over the whole 90 x 90 m map (docs/REGION1_DESIGN.md): campsite, northern forest (ancient pines), frozen lake (sustainable fishing, a rescue on the ice), logging outpost (restore the sawmill: planks), research outpost (deep cold, the geothermal regulator) and mountain pass (iron deposits, a survivor group, the Pass Waystation that concludes the region). Each has a landmark taller than the trees, a salvage site, survivors and a heat route.
- **P3A, salvage sites:** ruins and abandoned camps are caches on the surface: searchable from the start, from the structure's front (3.2 m), giving supplies and a find (a blueprint or an item) on the first search even when nothing fits in storage.
- **P3A, explored areas open their routes:** an area's relay plots open once its salvage site has been searched (`ConstructionSite.requires_find`), so exploring is what extends the frost line toward new opportunities, and the camp is never flooded with plots at once.
- **P3A, deep cold:** a region condition: inside it exposure drains warmth three times as fast (`PlayerSurvival.register_cold_zone`); the HUD says "Deep cold". Insulated clothing and the portable heater (P5) answer it.
- **P3A, no time gates (applied in P4):** no plot waits for a Cold Surge; the geothermal station needs the regulator from the research outpost instead. Cold Surges stay survival events.
- **Playtest, storage panel:** the backpack column is on the left, the settlement's storage on the right.
