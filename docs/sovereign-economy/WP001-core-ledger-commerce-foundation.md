# MAX Sovereign Economy — WP001 Core Ledger & Commerce Foundation

**Status:** implementation candidate on an isolated work branch; not deployed or financially enabled.  
**Repository:** `openportalmax1/Planetary-max-`  
**Base:** `copilot/qal-node-registration`  
**Branch:** `work/wp001-sovereign-economy-core`

## Objective

Establish shared, auditable economic primitives for MAX CHESS, MAX SPORTS, MAX-MARKETPLACE, MAX GEOS, MAX MUSIC and future MAX services without coupling each product to a separate wallet, payment provider, or entitlement implementation.

## Implemented in this work package

The additive D1 migration `migrations/0002_sovereign_economy_core.sql` introduces:

- Participants and typed economic accounts.
- Integer-minor-unit, double-entry transactions with idempotency keys.
- Database guards requiring balanced debits and credits before posting, matching account/transaction currencies, open accounts, and immutable posted entries.
- Escrow/hold records.
- External settlement attempts and deduplicated provider-event evidence.
- Product entitlements and delivery records.
- Append-only style audit event records.

## Accounting invariants

1. Money-like values are integer minor units; floating-point balances are not used.
2. Every posted transaction has at least two entries and total debits equal total credits.
3. Each entry's account currency matches its transaction currency.
4. Posted entries and posted transactions cannot be edited; corrections use explicit reversal transactions.
5. Every write path must be idempotent and carry a correlation/reference.
6. Provider events are not trusted until signature/authenticity verification has succeeded.
7. Entitlements activate only after the relevant transaction reaches the approved settlement state.
8. No wallet balance is authoritative by itself; balances are derived from posted ledger entries and active holds.

## Product integration order

1. MAX-MARKETPLACE: catalogue/order → reservation/escrow → settlement evidence → ledger posting → provenance/entitlement → delivery.
2. MAX CHESS and MAX SPORTS: paid access, event entry, subscriptions, prize/award obligations only after their product-specific rules and legal review.
3. MAX GEOS: commissioned deliverables and service entitlements.
4. MAX MUSIC: creator/label revenue allocation and licensed delivery after rights and contracts are verified.
5. Shared identity and ICV routing: map authenticated principals to economic participants only through approved identity contracts.

## Explicitly not enabled

- No live card, bank, Base USDC, or other settlement adapter.
- No private-key storage, crypto custody, minting, token issuance, or on-chain transaction signing.
- No P2P wagering, staking, anonymous liquidity transfer, or compute marketplace settlement.
- No automatic creator payout or tax/compliance decision.
- No production account provisioning, customer access, or deployment.
- No changes to the existing marketplace order API or current payment-disabled behavior in this package.

These are deliberately separated because schema support is not payment authorization, custody capability, legal approval, or proof of funds.

## Human / external release gates

- Confirm repository and deployment authority, Cloudflare account, D1 target and budget.
- Approve participant identity, roles, KYC/AML and sanctions obligations where applicable.
- Approve creator/artist rights, marketplace terms, refund/dispute policy and privacy/retention.
- Select and contract payment/settlement providers; independently review Base USDC integration and custody model if pursued.
- Security review of ledger posting, webhook verification, access control, reconciliation, backup and incident response.
- Approve pilot scope and named operators.

## Validation required before merge

- Apply migration to a disposable local D1 database.
- Test balanced posting, unbalanced rejection, currency mismatch, closed-account rejection, duplicate idempotency, immutable posted entries, reversals, hold lifecycle, provider-event replay, entitlement gating, and delivery idempotency.
- Run the full repository typecheck/build/test suite.
- Review migration compatibility with the existing production schema and branch history.

A green test suite is not production approval. This work package intentionally does not deploy or enable money movement.
