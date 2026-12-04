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
- **Phase 4, health recovery:** 1/s while not exposed and warmth > 0 (spec is silent; without it damage would be permanent).
- **Phase 4, heat without fuel:** *superseded in 5A* (the campfire burns wood; the stove stays fuel-free as the permanent warm spot).
- **Phase 4, warm shelter:** a warm shelter warms like a fire (8/s) and becomes the respawn point when used; an unheated shelter only stops warmth loss. *Since 5B "warm" means its ground is thawed.*
- **Phase 4, dropped pack:** dying empty-handed keeps the existing pack; only a death that drops something replaces it.
- **Phase 5A, plots:** geothermal station on the hot spring opens after the storage expansion; three relay plots open after geothermal (one chains off another). Free placement is still open; Phase 6B needs some way to add heating capacity ("two extra campfires" in the surge warning).
- **Phase 5A, campfire needs stored wood to burn;** with no demand it burns nothing but still holds its zone while it has fuel.
- **Phase 5A, fuel before construction:** the storage step keeps a 10-wood fuel reserve once a campfire stands.
- **Phase 5B, thaw as a shrinking circle:** a zone's thawed ground is radius x thaw level, so refreezing visibly creeps in from the edge and gameplay matches what the ground shows.
- **Phase 5B, what pauses:** only finished buildings that need heat (shelter now; production buildings later). Storage keeps working, so nothing held is ever lost to a refreeze.
- **Phase 5B, roads:** an old road is revealed once and stays revealed, but is only faster while its ground is thawed; snow covers it again when it refreezes.
- **Phase 4, coats:** defined as data with the insulation bound enforced; obtaining them waits for equipment (Phase 12).
- **Phase 6A, weather transitions:** each state lists the states it may change into, so weather escalates one step at a time (clear never jumps to blizzard). Heavy snow waits until 5:00 and blizzards until 15:00, after the first Cold Surge.
- **Phase 6A, regular-weather heat demand:** heavy snow 1.2x, blizzard 1.5x (spec gives only the Cold Surge's 2.0x).
- **Phase 6A, movement and visibility:** weather does not change walking speed or visibility yet; 6C decides the presentation side.
