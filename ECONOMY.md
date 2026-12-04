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

Not yet measured: real round-trip times (Phase 7 calibration).

## Calibration log (spec 16.3)

Empty until Phase 7.
