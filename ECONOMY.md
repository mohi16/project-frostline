# Economy

Rules: [PROJECT_FROSTLINE_SPEC.md](PROJECT_FROSTLINE_SPEC.md) sections 11–15.

Key invariants (enforced by tests from the phase that introduces them):

- Amounts are integer milli-units (1 wood = 1000); per-tick remainders are carried and saved.
- Transactions resolve explicitly (accepted/rejected, fulfilled/unmet); stocks are never clamped.
- Conservation: `stored + reserved + carried + held_by_workers + dropped_caches = start + produced - consumed - documented_losses`.

## Status (Phase 2)

Sim tick rate: 10 Hz. All values below live in `data/` and are initial test values.

- `ResourceLedger` (`sim/economy/`) is the only place amounts change: `produce` (gathering) and `transfer` (deposit). Inventories: `player` (backpack, 12 units total) and `storage` (60 wood / 40 stone / 40 food, starts with 20 food).
- Gathering = production; depositing = transfer. A gather's rejected part stays in the node; a deposit's rejected part stays in the backpack.
- Deposit: one unit every 0.08 s while within 2.5 m of storage.

| Node | Resource | Yield / cycle | Cycle | Holds | Regrowth |
|---|---|---:|---:|---:|---:|
| Tree | wood | 2 | 2.0 s | 8 | 2 / min |
| Rock | stone | 2 | 2.5 s | 6 | 1 / min |
| Forage bush | food | 1 | 1.5 s | 3 | 1 / min |

Gather reach: 2 m (centre to centre). Regrowth is integer milli-units per tick with the remainder carried, so a minute of ticks adds exactly the per-minute rate.

## Construction (Phase 3)

| Building | Cost | Effect now | Opens when |
|---|---|---|---|
| Campfire | 8 wood | Visual only (heat is Phase 5A) | New game |
| Basic shelter | 12 wood, 4 stone | Visual only (respawn/housing are Phase 4/8) | Campfire complete |
| Storage expansion | 15 wood, 5 stone | Storage +40 wood, +20 stone, +20 food | Shelter complete |

- Each active site is a **reserved** ledger inventory capped at its cost. `transfer` cannot take from it; only `release` (cancel refund) and `consume` (completion) can. Over-delivery is rejected and stays with the player.
- Completion consumes the delivered materials (`total_consumed`). Conservation now reads `stored + reserved + carried = start + produced - consumed`.
- **Cancel** (hold C / gamepad B for 1 s at a site): refunds everything delivered, storage first, overflow to the backpack. All or nothing: if storage plus backpack cannot hold the whole refund, nothing moves and the site says "No room to refund". The site stays open with nothing delivered. No cancellation cost.
- **Storage step** (at the depot): deposit what active sites do not need, then pick up from storage what they still need. The backpack therefore keeps construction materials when passing storage.
- **No-softlock rule:** the player never gathers more of a resource than active sites still need plus free storage for it. Every carried unit can always be delivered or deposited. The HUD says "<resource> storage is full" when this stops gathering.
- Softlock check for the first shelter: shelter needs 16 units with a 12-unit backpack, so partial deliveries are required and supported. Sites accept materials directly, so storage capacity never blocks building. Nodes regrow and manual gathering is always available.

## Measured manual rates (Phase 3, bot with real movement input)

From `tests/game/test_campsite_playthrough.gd`: a bot plays the real scene through the movement actions, at fixed 60 fps. It is an optimal player (straight lines, no hesitation), so humans will be slower.

| Metric | Spec target | Measured | |
|---|---|---|---|
| First resource | < 10 s | 3.6 s | OK |
| First construction (campfire) | < 1 min | 12.1 s | OK |
| First shelter | 2-3 min ("warm" needs Phase 4) | 35.6 s | Too fast |
| Storage expansion done | - | 69.5 s | - |
| Wood round trip (12 units, gather + carry + deposit) | 25-40 s | 17.8-23.4 s | Too fast |
| Effective manual wood rate | 18-29 /min | 36.1 /min | Too fast |
| Stone round trip / rate | - | 19.9-29.3 s / 30.2 /min | - |

Why faster than spec:
1. No deep-snow slowdown yet: the spec's 0.8x outside the frost line arrives in Phase 5B. That alone brings a wood trip to about 20 s.
2. The guaranteed campsite trees are 8-11 m from storage; the spec's round trip implies roughly 15-25 m.
3. The bot never hesitates or explores.

Not changed now: spec section 18 puts Region 1 tuning at the Phase 7 gate, with human playtests. Candidate levers then: move the guaranteed trees farther out, lower tree capacity, or raise the shelter cost.

## Calibration log (spec 16.3)

Empty until Phase 7.
