# MAX Sovereign Economy — WP002 Ledger Engine

**Status:** implementation candidate; not deployed.  
**Branch:** `work/wp001-sovereign-economy-core`  
**Parent review:** [WP001 PR #1](https://github.com/openportalmax1/Planetary-max-/pull/1)

## Delivered

- `src/economy/ledger.ts`: typed ledger posting service.
- `migrations/0003_economic_idempotency_digest.sql`: stores a canonical request digest alongside the unique idempotency key.
- Validates balanced integer-minor-unit entries, safe integer limits, account existence/open state, currency consistency and bounded input size.
- Posts transaction, entries, audit event and final status through one D1 batch.
- Replays an identical posted request without duplicating entries; rejects reuse of a key for different content.

## Boundaries

This service is internal accounting, not payment processing or custody. It does not authorize a user to debit another participant's accounts. Product APIs must establish ownership/authority before calling it. Provider callbacks require independently verified signatures before they can create settlement evidence. Holds and payouts are not automatically captured or released.

## Validation still required

Run the migrations against disposable D1, compile with the repository TypeScript configuration, and add automated D1 integration tests for successful posting, mismatch, unbalanced input, closed/missing account, replay, changed-payload key reuse, rollback and concurrent duplicate requests. This PR does not deploy or enable external money movement.
