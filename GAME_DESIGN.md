# Game design summary

Full design: [PROJECT_FROSTLINE_SPEC.md](PROJECT_FROSTLINE_SPEC.md), sections 0–14. This file holds a short summary plus any design decisions made during development.

- **Pitch:** push the frost line back. Heat is territory; Cold Surges try to take it away.
- **Loop:** explore, gather, haul home, build, make heat, thaw ground (reveals caches), rescue survivors, automate, prepare for the Cold Surge, hold the line.
- **Player:** direct control, automatic proximity actions, physical backpack stacking. Health and warmth only.
- **Region 1 (Frozen Forest)** is the only region in scope. Regions 2–5 are hypotheses.
- **Model:** premium, PC (Steam) first. No timers, ads, or premium currency.

## Decisions log

- **Phase 3, campsite plots:** buildings go on fixed plots that open in tutorial order (campfire, then shelter, then storage expansion). Free placement waits until a building needs it.
- **Phase 3, interaction priority:** cancel > deliver > storage > gather; nearest wins within a kind.
- **Phase 3, storage serves construction:** at storage the backpack keeps and picks up what open sites need and unloads the rest.
- **Phase 3, cancel:** full refund, storage first then backpack; refused (nothing moves) if it cannot all fit.
- **Phase 3, no softlock:** the player never gathers what could not be delivered or stored.
