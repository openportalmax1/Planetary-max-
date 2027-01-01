-- MAX Sovereign Economy — WP001
-- Internal accounting primitives only. This migration does not custody funds,
-- connect a payment provider, create tokens, or authorize financial activity.
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS economic_participants (
  participant_id TEXT PRIMARY KEY,
  participant_type TEXT NOT NULL CHECK (participant_type IN
    ('person','creator','label','studio','business','platform','service','treasury')),
  external_subject_ref TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','active','suspended','closed')),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE (participant_type, external_subject_ref)
);

CREATE TABLE IF NOT EXISTS economic_accounts (
  account_id TEXT PRIMARY KEY,
  participant_id TEXT NOT NULL REFERENCES economic_participants(participant_id) ON DELETE RESTRICT,
  account_kind TEXT NOT NULL CHECK (account_kind IN
    ('available','escrow','creator_revenue','platform_revenue','fee_revenue','reserve','clearing','liability')),
  currency TEXT NOT NULL CHECK (length(currency) BETWEEN 3 AND 12),
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','frozen','closed')),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE (participant_id, account_kind, currency)
);

CREATE INDEX IF NOT EXISTS idx_economic_accounts_participant
  ON economic_accounts(participant_id, status);

CREATE TABLE IF NOT EXISTS economic_transactions (
  transaction_id TEXT PRIMARY KEY,
  idempotency_key TEXT NOT NULL UNIQUE,
  transaction_type TEXT NOT NULL CHECK (transaction_type IN
    ('purchase','refund','creator_royalty','platform_fee','escrow_fund','escrow_release',
     'escrow_refund','payout','payout_reversal','compute_usage','game_prize','manual_adjustment')),
  currency TEXT NOT NULL CHECK (length(currency) BETWEEN 3 AND 12),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','posted','reversed','void')),
  reference_type TEXT,
  reference_id TEXT,
  description TEXT,
  created_by TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  posted_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_economic_transactions_reference
  ON economic_transactions(reference_type, reference_id);
CREATE INDEX IF NOT EXISTS idx_economic_transactions_status
  ON economic_transactions(status, created_at);

CREATE TABLE IF NOT EXISTS economic_entries (
  entry_id TEXT PRIMARY KEY,
  transaction_id TEXT NOT NULL REFERENCES economic_transactions(transaction_id) ON DELETE RESTRICT,
  account_id TEXT NOT NULL REFERENCES economic_accounts(account_id) ON DELETE RESTRICT,
  direction TEXT NOT NULL CHECK (direction IN ('debit','credit')),
  amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
  memo TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE INDEX IF NOT EXISTS idx_economic_entries_transaction
  ON economic_entries(transaction_id);
CREATE INDEX IF NOT EXISTS idx_economic_entries_account
  ON economic_entries(account_id, created_at);

CREATE TRIGGER IF NOT EXISTS economic_entry_insert_guard
BEFORE INSERT ON economic_entries
BEGIN
  SELECT CASE WHEN (SELECT status FROM economic_transactions WHERE transaction_id = NEW.transaction_id) <> 'draft'
    THEN RAISE(ABORT, 'entries may only be added to draft transactions') END;
  SELECT CASE WHEN (SELECT currency FROM economic_accounts WHERE account_id = NEW.account_id)
                        <> (SELECT currency FROM economic_transactions WHERE transaction_id = NEW.transaction_id)
    THEN RAISE(ABORT, 'entry account currency must match transaction currency') END;
  SELECT CASE WHEN (SELECT status FROM economic_accounts WHERE account_id = NEW.account_id) <> 'open'
    THEN RAISE(ABORT, 'entry account must be open') END;
END;

CREATE TRIGGER IF NOT EXISTS economic_entry_update_guard
BEFORE UPDATE ON economic_entries
BEGIN
  SELECT CASE WHEN
    (SELECT status FROM economic_transactions WHERE transaction_id = OLD.transaction_id) <> 'draft'
    OR (SELECT status FROM economic_transactions WHERE transaction_id = NEW.transaction_id) <> 'draft'
    THEN RAISE(ABORT, 'entries may only be changed while both transactions are draft') END;
  SELECT CASE WHEN (SELECT currency FROM economic_accounts WHERE account_id = NEW.account_id)
                        <> (SELECT currency FROM economic_transactions WHERE transaction_id = NEW.transaction_id)
    THEN RAISE(ABORT, 'entry account currency must match transaction currency') END;
  SELECT CASE WHEN (SELECT status FROM economic_accounts WHERE account_id = NEW.account_id) <> 'open'
    THEN RAISE(ABORT, 'entry account must be open') END;
END;

CREATE TRIGGER IF NOT EXISTS economic_entry_delete_guard
BEFORE DELETE ON economic_entries
WHEN (SELECT status FROM economic_transactions WHERE transaction_id = OLD.transaction_id) <> 'draft'
BEGIN
  SELECT RAISE(ABORT, 'posted ledger entries are immutable');
END;

CREATE TRIGGER IF NOT EXISTS economic_transaction_post_guard
BEFORE UPDATE OF status ON economic_transactions
WHEN NEW.status = 'posted' AND OLD.status = 'draft'
BEGIN
  SELECT CASE WHEN
    (SELECT COUNT(*) FROM economic_entries WHERE transaction_id = NEW.transaction_id) < 2
    THEN RAISE(ABORT, 'a posted transaction requires at least two entries') END;
  SELECT CASE WHEN
    (SELECT COALESCE(SUM(CASE WHEN direction = 'debit' THEN amount_minor ELSE 0 END),0)
       FROM economic_entries WHERE transaction_id = NEW.transaction_id)
    <>
    (SELECT COALESCE(SUM(CASE WHEN direction = 'credit' THEN amount_minor ELSE 0 END),0)
       FROM economic_entries WHERE transaction_id = NEW.transaction_id)
    THEN RAISE(ABORT, 'transaction debits and credits must balance') END;
  SELECT CASE WHEN EXISTS (
    SELECT 1 FROM economic_entries e
    JOIN economic_accounts a ON a.account_id = e.account_id
    WHERE e.transaction_id = NEW.transaction_id
      AND (a.currency <> NEW.currency OR a.status <> 'open')
  ) THEN RAISE(ABORT, 'all posting accounts must be open and use the transaction currency') END;
  SELECT CASE WHEN NEW.posted_at IS NULL
    THEN RAISE(ABORT, 'posted_at is required') END;
END;

CREATE TRIGGER IF NOT EXISTS economic_posted_transaction_immutable
BEFORE UPDATE ON economic_transactions
WHEN OLD.status = 'posted'
BEGIN
  SELECT RAISE(ABORT, 'posted transactions are immutable; use a reversal transaction');
END;

CREATE TABLE IF NOT EXISTS economic_holds (
  hold_id TEXT PRIMARY KEY,
  transaction_id TEXT NOT NULL REFERENCES economic_transactions(transaction_id) ON DELETE RESTRICT,
  account_id TEXT NOT NULL REFERENCES economic_accounts(account_id) ON DELETE RESTRICT,
  amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
  currency TEXT NOT NULL,
  hold_reason TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','released','captured','expired','cancelled')),
  expires_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  resolved_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_economic_holds_account_status
  ON economic_holds(account_id, status);

CREATE TABLE IF NOT EXISTS economic_settlements (
  settlement_id TEXT PRIMARY KEY,
  transaction_id TEXT NOT NULL REFERENCES economic_transactions(transaction_id) ON DELETE RESTRICT,
  rail TEXT NOT NULL CHECK (rail IN ('card_provider','bank_transfer','base_usdc','internal','other')),
  provider_reference TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','submitted','confirmed','failed','reversed','cancelled')),
  amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
  currency TEXT NOT NULL,
  evidence_ref TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE (rail, provider_reference)
);

CREATE INDEX IF NOT EXISTS idx_economic_settlements_status
  ON economic_settlements(status, created_at);

CREATE TABLE IF NOT EXISTS economic_provider_events (
  provider_event_id TEXT PRIMARY KEY,
  rail TEXT NOT NULL,
  provider_reference TEXT NOT NULL,
  event_type TEXT NOT NULL,
  payload_digest TEXT NOT NULL,
  verification_status TEXT NOT NULL DEFAULT 'unverified'
    CHECK (verification_status IN ('unverified','verified','rejected')),
  processed_at TEXT,
  received_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE (rail, provider_reference, event_type)
);

CREATE TABLE IF NOT EXISTS economic_entitlements (
  entitlement_id TEXT PRIMARY KEY,
  participant_id TEXT NOT NULL REFERENCES economic_participants(participant_id) ON DELETE RESTRICT,
  product_type TEXT NOT NULL,
  product_id TEXT NOT NULL,
  source_transaction_id TEXT REFERENCES economic_transactions(transaction_id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','active','suspended','revoked','expired')),
  starts_at TEXT,
  expires_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE (participant_id, product_type, product_id, source_transaction_id)
);

CREATE INDEX IF NOT EXISTS idx_economic_entitlements_participant
  ON economic_entitlements(participant_id, status);

CREATE TABLE IF NOT EXISTS economic_deliveries (
  delivery_id TEXT PRIMARY KEY,
  entitlement_id TEXT NOT NULL REFERENCES economic_entitlements(entitlement_id) ON DELETE RESTRICT,
  delivery_type TEXT NOT NULL CHECK (delivery_type IN ('digital_asset','service_access','license','download','event_access','compute_job','other')),
  target_ref TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued','delivered','failed','revoked')),
  idempotency_key TEXT NOT NULL UNIQUE,
  evidence_digest TEXT,
  delivered_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE INDEX IF NOT EXISTS idx_economic_deliveries_entitlement
  ON economic_deliveries(entitlement_id, status);

CREATE TABLE IF NOT EXISTS economic_audit_events (
  audit_event_id TEXT PRIMARY KEY,
  actor_ref TEXT,
  action TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  outcome TEXT NOT NULL CHECK (outcome IN ('accepted','rejected','deferred')),
  evidence_digest TEXT,
  correlation_id TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE INDEX IF NOT EXISTS idx_economic_audit_entity
  ON economic_audit_events(entity_type, entity_id, created_at);
