-- MAX Sovereign Economy — WP002 idempotency payload binding
ALTER TABLE economic_transactions ADD COLUMN request_digest TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS idx_economic_transactions_idempotency_digest
  ON economic_transactions(idempotency_key, request_digest);
