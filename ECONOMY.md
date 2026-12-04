# Economy

Rules: [PROJECT_FROSTLINE_SPEC.md](PROJECT_FROSTLINE_SPEC.md) sections 11–15.

Key invariants (enforced by tests from the phase that introduces them):

- Amounts are integer milli-units (1 wood = 1000); per-tick remainders are carried and saved.
- Transactions resolve explicitly (accepted/rejected, fulfilled/unmet); stocks are never clamped.
- Conservation: `stored + reserved + carried + held_by_workers + dropped_caches = start + produced - consumed - documented_losses`.

## Status

Phase 1: no economy yet. Sim tick rate: 10 Hz (`data/balance/default_balance.tres`).

## Calibration log (spec 16.3)

Empty until Phase 7.
