export type LedgerDirection = 'debit' | 'credit';

export type LedgerLine = {
  accountId: string;
  direction: LedgerDirection;
  amountMinor: number;
  memo?: string;
};

export type PostLedgerInput = {
  idempotencyKey: string;
  transactionType: string;
  currency: string;
  referenceType?: string;
  referenceId?: string;
  description?: string;
  createdBy: string;
  lines: LedgerLine[];
};

export type PostLedgerResult = {
  transactionId: string;
  status: 'posted';
  replayed: boolean;
};

const ID_RE = /^[A-Za-z0-9._:-]{1,128}$/;
const CURRENCY_RE = /^[A-Z0-9]{3,12}$/;

async function digest(value: unknown): Promise<string> {
  const bytes = new TextEncoder().encode(JSON.stringify(value));
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  return [...hash].map((part) => part.toString(16).padStart(2, '0')).join('');
}

/**
 * Posts a balanced, same-currency ledger transaction atomically.
 * This records internal accounting only; it does not move external funds.
 */
export async function postBalancedTransaction(
  db: D1Database,
  input: PostLedgerInput,
): Promise<PostLedgerResult> {
  if (!ID_RE.test(input.idempotencyKey) || !ID_RE.test(input.createdBy)) {
    throw new Error('Invalid idempotency key or actor reference');
  }
  if (!CURRENCY_RE.test(input.currency)) throw new Error('Currency must be uppercase alphanumeric');
  if (!Array.isArray(input.lines) || input.lines.length < 2 || input.lines.length > 100) {
    throw new Error('A transaction requires between 2 and 100 ledger lines');
  }

  let debits = 0;
  let credits = 0;
  for (const line of input.lines) {
    if (!ID_RE.test(line.accountId) || !Number.isSafeInteger(line.amountMinor) || line.amountMinor <= 0) {
      throw new Error('Invalid ledger line');
    }
    if (line.direction === 'debit') debits += line.amountMinor;
    else if (line.direction === 'credit') credits += line.amountMinor;
    else throw new Error('Invalid ledger direction');
    if (!Number.isSafeInteger(debits) || !Number.isSafeInteger(credits)) throw new Error('Transaction amount exceeds safe integer range');
  }
  if (debits !== credits) throw new Error('Debits and credits must balance');

  const canonical = {
    transactionType: input.transactionType,
    currency: input.currency,
    referenceType: input.referenceType ?? null,
    referenceId: input.referenceId ?? null,
    description: input.description ?? null,
    createdBy: input.createdBy,
    lines: input.lines.map(line => ({
      accountId: line.accountId,
      direction: line.direction,
      amountMinor: line.amountMinor,
      memo: line.memo ?? null,
    })),
  };
  const requestDigest = await digest(canonical);
  const existing = await db.prepare(
    'SELECT transaction_id, request_digest, status FROM economic_transactions WHERE idempotency_key = ?'
  ).bind(input.idempotencyKey).first<{ transaction_id: string; request_digest: string | null; status: string }>();

  if (existing) {
    if (existing.request_digest !== requestDigest) throw new Error('Idempotency key was already used for a different transaction');
    if (existing.status !== 'posted') throw new Error('An earlier request with this idempotency key is not posted');
    return { transactionId: existing.transaction_id, status: 'posted', replayed: true };
  }

  const accountIds = [...new Set(input.lines.map(line => line.accountId))];
  const placeholders = accountIds.map(() => '?').join(',');
  const accounts = await db.prepare(
    `SELECT account_id, currency, status FROM economic_accounts WHERE account_id IN (${placeholders})`
  ).bind(...accountIds).all<{ account_id: string; currency: string; status: string }>();
  const accountMap = new Map((accounts.results ?? []).map(account => [account.account_id, account]));
  for (const accountId of accountIds) {
    const account = accountMap.get(accountId);
    if (!account || account.status !== 'open' || account.currency !== input.currency) {
      throw new Error('Every ledger account must exist, be open, and use the transaction currency');
    }
  }

  const transactionId = `econ_${crypto.randomUUID()}`;
  const now = new Date().toISOString();
  const statements = [
    db.prepare(
      `INSERT INTO economic_transactions
       (transaction_id, idempotency_key, transaction_type, currency, status, reference_type, reference_id,
        description, created_by, request_digest, posted_at)
       VALUES (?, ?, ?, ?, 'draft', ?, ?, ?, ?, ?, NULL)`
    ).bind(transactionId, input.idempotencyKey, input.transactionType, input.currency,
      input.referenceType ?? null, input.referenceId ?? null, input.description ?? null,
      input.createdBy, requestDigest),
    ...input.lines.map((line, index) => db.prepare(
      `INSERT INTO economic_entries (entry_id, transaction_id, account_id, direction, amount_minor, memo)
       VALUES (?, ?, ?, ?, ?, ?)`
    ).bind(`entry_${crypto.randomUUID()}_${index}`, transactionId, line.accountId,
      line.direction, line.amountMinor, line.memo ?? null)),
    db.prepare(
      `UPDATE economic_transactions SET status = 'posted', posted_at = ?
       WHERE transaction_id = ? AND status = 'draft'`
    ).bind(now, transactionId),
    db.prepare(
      `INSERT INTO economic_audit_events
       (audit_event_id, actor_ref, action, entity_type, entity_id, outcome, evidence_digest, correlation_id)
       VALUES (?, ?, 'ledger.transaction.posted', 'economic_transaction', ?, 'accepted', ?, ?)`
    ).bind(`audit_${crypto.randomUUID()}`, input.createdBy, transactionId, requestDigest, input.idempotencyKey),
  ];

  try {
    await db.batch(statements);
    return { transactionId, status: 'posted', replayed: false };
  } catch (error) {
    // Concurrent identical requests can race between the initial lookup and
    // the atomic batch. Resolve the unique-key winner as an idempotent replay.
    const winner = await db.prepare(
      'SELECT transaction_id, request_digest, status FROM economic_transactions WHERE idempotency_key = ?'
    ).bind(input.idempotencyKey).first<{ transaction_id: string; request_digest: string | null; status: string }>();
    if (winner) {
      if (winner.request_digest !== requestDigest) {
        throw new Error('Idempotency key was concurrently used for a different transaction');
      }
      if (winner.status === 'posted') {
        return { transactionId: winner.transaction_id, status: 'posted', replayed: true };
      }
    }
    throw error;
  }
}
