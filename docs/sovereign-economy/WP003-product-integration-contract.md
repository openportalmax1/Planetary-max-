# MAX Sovereign Economy — WP003 Product Integration Contract

**Status:** architecture contract / implementation plan  
**Repository:** `openportalmax1/Planetary-max-`  
**Branch:** `work/wp001-sovereign-economy-core`  
**Parent review:** WP001–WP002 draft PR #1

## 1. Purpose

Define one economic integration boundary for MAX Internet and its product ecosystem. Product services request economic operations through a shared contract; they do not create independent wallets, payment state machines, or untracked revenue balances.

## 2. Canonical flow

`Authenticated principal → product order/usage → price quote → authorization/reservation → verified settlement evidence → ledger posting → entitlement → fulfillment → reconciliation`

Rules:
- Product services own product rules, catalogues, usage measurements and delivery.
- The economy service owns ledger records, idempotency, settlement evidence, entitlements and financial audit references.
- Identity/ICV supplies an authenticated principal and approved participant mapping. A client-supplied participant ID is never sufficient authorization.
- No entitlement is marked paid/active solely because an order or reservation exists.
- Provider callbacks must be independently authenticated and deduplicated before they can be treated as settlement evidence.
- Reversals and refunds are compensating transactions; posted ledger rows are not edited.
- Amounts use integer minor units and explicit currency. No floating point financial arithmetic.

## 3. Shared contract surface

Initial internal TypeScript contract (not yet a public HTTP API):

- `quote(input)`: returns a server-calculated quote with currency, itemization, expiry and product reference.
- `reserve(input)`: records a time-bounded reservation/hold; does not imply payment.
- `recordSettlement(input)`: accepts only verified settlement evidence from a trusted adapter.
- `postRevenue(input)`: posts balanced ledger entries under an idempotency key.
- `grantEntitlement(input)`: grants only after the configured settlement/authorization policy is satisfied.
- `fulfill(input)`: invokes product delivery with a separate idempotency key and records evidence.
- `reverse(input)`: creates compensating entries and updates the related entitlement/delivery state according to policy.
- `reconcile(input)`: compares product orders, ledger postings, provider settlements and fulfillment evidence.

All calls carry `productCode`, `principalRef`, `correlationId`, `idempotencyKey`, `referenceType` and `referenceId`. Product-specific payloads are schema-versioned.

## 4. Product adapters and revenue events

| Product | Revenue events | Required product evidence |
|---|---|---|
| MAX Internet | subscriptions, approved API usage, compute jobs, hosting/infrastructure services | authenticated usage record, price schedule, customer authorization, job/service completion |
| MAX-MARKETPLACE | eligible sales, platform fees, service commissions | order, item price, seller/rights status, settlement, fulfillment |
| MAX CHESS | subscriptions, paid access, authorized event services | product entitlement, event rules, customer authorization |
| MAX SPORTS | subscriptions, approved event access and services | event/access policy, eligibility, delivery evidence |
| MAX GEOS | commissioned work, enterprise services, licensed deliverables | statement of work, acceptance evidence, rights/contract state |
| MAX MUSIC | licensed distribution, studio services, subscriptions and creator allocations | rights/territory evidence, approved split sheet, usage statement, delivery |

Product adapters must not infer rights, eligibility, price, tax, or identity from untrusted client payloads.

## 5. MAX Internet initial revenue architecture

Prioritize revenue sources that can be metered and fulfilled with clear evidence:

1. Subscription access to defined MAX Internet service tiers.
2. Metered API/service usage with published server-side price schedules and usage ceilings.
3. Compute jobs with explicit resource, duration, completion and customer acceptance records.
4. Hosting/infrastructure service contracts with measured service periods.
5. Marketplace fees on completed, eligible transactions.

For each stream, establish: product SKU, price version, currency, tax treatment, customer terms, refund policy, usage cap, fulfillment proof, ledger mapping, support owner and reconciliation report.

## 6. Ledger mapping

- Gross customer consideration: debit settlement-clearing / credit customer-obligation or revenue-clearing according to the accounting policy.
- Platform fee: separate fee-revenue allocation; do not silently net it from creator/supplier proceeds.
- Seller/creator payable: explicit liability account and approved split schedule.
- Refund: compensating transaction referencing the original posting.
- Compute supplier obligation: record only from verified completed usage and the approved supplier agreement.
- Taxes, reserves and chargebacks: separate liability/reserve accounts after accounting policy is approved.

The precise chart of accounts and recognition timing require an accountant-approved policy. This contract does not prescribe GAAP/IFRS treatment.

## 7. P2P compute, stakes, wagering and liquidity

P2P compute can be developed as a metered service marketplace: node registration, capability/health checks, job authorization, resource measurement, completion evidence, dispute window, and supplier payable calculation.

Staking, wagering, prize pools, anonymous liquidity transfer, token issuance and on-chain settlement are excluded from the initial commercial release. They require separate jurisdiction-specific legal analysis, risk controls, custody/security design and explicit authorization. They must not be disguised as ordinary compute or subscription transactions.

## 8. Security and operational requirements

- Server-side price calculation; no client-authoritative amounts.
- Authenticated user-to-participant mapping and per-product authorization.
- Signed, replay-resistant provider webhooks and strict event deduplication.
- Idempotency at order, settlement, ledger, entitlement and delivery boundaries.
- Rate limits, quotas, abuse controls and usage anomaly detection.
- Tenant isolation and least-privilege service bindings.
- Reconciliation, audit export, dispute workflow, backups and tested recovery.
- Secrets remain in managed secret storage; never commit provider credentials or private keys.
- Observability without logging passwords, payment credentials or unnecessary personal data.

## 9. Rollout stages

- E0: schema and internal ledger foundation (WP001).
- E1: ledger service and invariant tests (WP002).
- E2: product integration contract and adapter skeletons (WP003).
- E3: MAX Internet subscription and metered-service pilot, initially simulated.
- E4: marketplace order/fulfillment integration and product adapters.
- E5: external settlement provider selection, contracting, security review and authorized sandbox tests.
- E6: limited paid pilot after human signoffs, reconciliation and incident-response readiness.
- E7: broader rollout only after measured pilot acceptance.

## 10. Human gates

Required before real revenue collection: confirm deployment authority and Cloudflare resources; choose and contract the payment provider; approve business entity, pricing, taxes, customer terms, privacy/retention, refund/dispute policies, identity requirements and support/finance ownership; authorize pilot and production release.

**A deployed endpoint, ledger entry, test payment or green CI run is not proof of customer revenue.**
