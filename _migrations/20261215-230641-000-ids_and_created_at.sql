-- Every record has its own internal ID and the moment it was made. Synced
-- rows keep their IDs (Monarch's, or the numbers SQLite gave them) and were
-- made when they were synced, a sync when it started; a row never synced
-- (synced_at 0) at the migration. A setting stays keyed by user and key and
-- gains a ULID beside it, made at the migration. SQLite cannot add a column
-- with a non-constant default, so each table is rebuilt
-- (https://sqlite.org/lang_altertable.html#otheralter) with its indexes and
-- triggers. The rebuilt transactions take new rowids, so their search index
-- is rebuilt from them.

CREATE TABLE IF NOT EXISTS accounts_new (
    id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL DEFAULT '',
    account_type TEXT NOT NULL DEFAULT '',
    account_subtype TEXT NOT NULL DEFAULT '',
    display_balance REAL NOT NULL DEFAULT 0,
    current_balance REAL NOT NULL DEFAULT 0,
    credit_limit REAL NOT NULL DEFAULT 0,
    is_hidden INTEGER NOT NULL DEFAULT 0,
    is_asset INTEGER NOT NULL DEFAULT 0,
    is_manual INTEGER NOT NULL DEFAULT 0,
    is_closed INTEGER NOT NULL DEFAULT 0,
    include_in_net_worth INTEGER NOT NULL DEFAULT 1,
    data_provider TEXT NOT NULL DEFAULT '',
    icon TEXT NOT NULL DEFAULT '',
    logo_url TEXT NOT NULL DEFAULT '',
    mask TEXT NOT NULL DEFAULT '',
    monarch_created_at TEXT NOT NULL DEFAULT '',
    monarch_updated_at TEXT NOT NULL DEFAULT '',
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO accounts_new (id, display_name, account_type, account_subtype, display_balance, current_balance, credit_limit, is_hidden, is_asset, is_manual, is_closed, include_in_net_worth, data_provider, icon, logo_url, mask, monarch_created_at, monarch_updated_at, synced_at, user_id, created_at)
SELECT id, display_name, account_type, account_subtype, display_balance, current_balance, credit_limit, is_hidden, is_asset, is_manual, is_closed, include_in_net_worth, data_provider, icon, logo_url, mask, monarch_created_at, monarch_updated_at, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM accounts;

DROP TABLE accounts;

ALTER TABLE accounts_new RENAME TO accounts;

CREATE INDEX IF NOT EXISTS idx_accounts_user ON accounts(user_id);

CREATE TABLE IF NOT EXISTS transactions_new (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL DEFAULT '',
    amount REAL NOT NULL DEFAULT 0,
    merchant TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL DEFAULT '',
    category_id TEXT NOT NULL DEFAULT '',
    category_group_name TEXT NOT NULL DEFAULT '',
    category_group_type TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    tags_json TEXT NOT NULL DEFAULT '[]',
    pending INTEGER NOT NULL DEFAULT 0,
    hide_from_reports INTEGER NOT NULL DEFAULT 0,
    plaid_name TEXT NOT NULL DEFAULT '',
    is_recurring INTEGER NOT NULL DEFAULT 0,
    review_status TEXT NOT NULL DEFAULT '',
    needs_review INTEGER NOT NULL DEFAULT 0,
    is_split_transaction INTEGER NOT NULL DEFAULT 0,
    account_id TEXT NOT NULL DEFAULT '',
    monarch_created_at TEXT NOT NULL DEFAULT '',
    monarch_updated_at TEXT NOT NULL DEFAULT '',
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO transactions_new (id, date, amount, merchant, category, category_id, category_group_name, category_group_type, notes, tags_json, pending, hide_from_reports, plaid_name, is_recurring, review_status, needs_review, is_split_transaction, account_id, monarch_created_at, monarch_updated_at, synced_at, user_id, created_at)
SELECT id, date, amount, merchant, category, category_id, category_group_name, category_group_type, notes, tags_json, pending, hide_from_reports, plaid_name, is_recurring, review_status, needs_review, is_split_transaction, account_id, monarch_created_at, monarch_updated_at, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM transactions;

DROP TABLE transactions;

ALTER TABLE transactions_new RENAME TO transactions;

CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date);
CREATE INDEX IF NOT EXISTS idx_transactions_account_id ON transactions(account_id);
CREATE INDEX IF NOT EXISTS idx_transactions_category ON transactions(category);
CREATE INDEX IF NOT EXISTS idx_transactions_merchant ON transactions(merchant);
CREATE INDEX IF NOT EXISTS idx_transactions_user_date ON transactions(user_id, date);

CREATE TRIGGER IF NOT EXISTS transactions_ai AFTER INSERT ON transactions BEGIN
    INSERT INTO transactions_fts(rowid, id, merchant, category, notes)
    VALUES (new.rowid, new.id, new.merchant, new.category, new.notes);
END;

CREATE TRIGGER IF NOT EXISTS transactions_ad AFTER DELETE ON transactions BEGIN
    INSERT INTO transactions_fts(transactions_fts, rowid, id, merchant, category, notes)
    VALUES ('delete', old.rowid, old.id, old.merchant, old.category, old.notes);
END;

CREATE TRIGGER IF NOT EXISTS transactions_au AFTER UPDATE ON transactions BEGIN
    INSERT INTO transactions_fts(transactions_fts, rowid, id, merchant, category, notes)
    VALUES ('delete', old.rowid, old.id, old.merchant, old.category, old.notes);
    INSERT INTO transactions_fts(rowid, id, merchant, category, notes)
    VALUES (new.rowid, new.id, new.merchant, new.category, new.notes);
END;

INSERT INTO transactions_fts(transactions_fts) VALUES ('rebuild');

CREATE TABLE IF NOT EXISTS categories_new (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL DEFAULT '',
    group_name TEXT NOT NULL DEFAULT '',
    group_id TEXT NOT NULL DEFAULT '',
    group_type TEXT NOT NULL DEFAULT '',
    sort_order INTEGER NOT NULL DEFAULT 0,
    icon TEXT NOT NULL DEFAULT '',
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO categories_new (id, name, group_name, group_id, group_type, sort_order, icon, synced_at, user_id, created_at)
SELECT id, name, group_name, group_id, group_type, sort_order, icon, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM categories;

DROP TABLE categories;

ALTER TABLE categories_new RENAME TO categories;

CREATE INDEX IF NOT EXISTS idx_categories_user ON categories(user_id);

CREATE TABLE IF NOT EXISTS budgets_new (
    id TEXT PRIMARY KEY,
    category_id TEXT NOT NULL DEFAULT '',
    category_name TEXT NOT NULL DEFAULT '',
    month TEXT NOT NULL DEFAULT '',
    planned REAL NOT NULL DEFAULT 0,
    actual REAL NOT NULL DEFAULT 0,
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO budgets_new (id, category_id, category_name, month, planned, actual, synced_at, user_id, created_at)
SELECT id, category_id, category_name, month, planned, actual, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM budgets;

DROP TABLE budgets;

ALTER TABLE budgets_new RENAME TO budgets;

CREATE UNIQUE INDEX IF NOT EXISTS idx_budgets_cat_month ON budgets(user_id, category_id, month);

CREATE TABLE IF NOT EXISTS recurring_transactions_new (
    id TEXT PRIMARY KEY,
    merchant TEXT NOT NULL DEFAULT '',
    amount REAL NOT NULL DEFAULT 0,
    frequency TEXT NOT NULL DEFAULT '',
    next_date TEXT NOT NULL DEFAULT '',
    category_name TEXT NOT NULL DEFAULT '',
    account_id TEXT NOT NULL DEFAULT '',
    account_name TEXT NOT NULL DEFAULT '',
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO recurring_transactions_new (id, merchant, amount, frequency, next_date, category_name, account_id, account_name, synced_at, user_id, created_at)
SELECT id, merchant, amount, frequency, next_date, category_name, account_id, account_name, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM recurring_transactions;

DROP TABLE recurring_transactions;

ALTER TABLE recurring_transactions_new RENAME TO recurring_transactions;

CREATE INDEX IF NOT EXISTS idx_recurring_user ON recurring_transactions(user_id);

CREATE TABLE IF NOT EXISTS investments_new (
    id TEXT PRIMARY KEY,
    ticker TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL DEFAULT '',
    quantity REAL NOT NULL DEFAULT 0,
    basis REAL NOT NULL DEFAULT 0,
    total_value REAL NOT NULL DEFAULT 0,
    price REAL NOT NULL DEFAULT 0,
    synced_at INTEGER NOT NULL DEFAULT 0,
    security_id TEXT NOT NULL DEFAULT '',
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO investments_new (id, ticker, name, quantity, basis, total_value, price, synced_at, security_id, user_id, created_at)
SELECT id, ticker, name, quantity, basis, total_value, price, synced_at, security_id, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM investments;

DROP TABLE investments;

ALTER TABLE investments_new RENAME TO investments;

CREATE INDEX IF NOT EXISTS idx_investments_user ON investments(user_id);

CREATE TABLE IF NOT EXISTS account_snapshots_new (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL DEFAULT '',
    balance REAL NOT NULL DEFAULT 0,
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO account_snapshots_new (id, date, balance, synced_at, user_id, created_at)
SELECT id, date, balance, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM account_snapshots;

DROP TABLE account_snapshots;

ALTER TABLE account_snapshots_new RENAME TO account_snapshots;

CREATE UNIQUE INDEX IF NOT EXISTS idx_account_snapshots_date ON account_snapshots(user_id, date);

CREATE TABLE IF NOT EXISTS credit_scores_new (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    date TEXT NOT NULL DEFAULT '',
    score INTEGER NOT NULL DEFAULT 0,
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO credit_scores_new (id, date, score, synced_at, user_id, created_at)
SELECT id, date, score, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM credit_scores;

DROP TABLE credit_scores;

ALTER TABLE credit_scores_new RENAME TO credit_scores;

CREATE UNIQUE INDEX IF NOT EXISTS idx_credit_scores_date ON credit_scores(user_id, date);

CREATE TABLE IF NOT EXISTS sync_log_new (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    started_at INTEGER NOT NULL DEFAULT 0,
    completed_at INTEGER NOT NULL DEFAULT 0,
    status TEXT NOT NULL DEFAULT '',
    error_message TEXT NOT NULL DEFAULT '',
    accounts_synced INTEGER NOT NULL DEFAULT 0,
    transactions_synced INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO sync_log_new (id, started_at, completed_at, status, error_message, accounts_synced, transactions_synced, user_id, created_at)
SELECT id, started_at, completed_at, status, error_message, accounts_synced, transactions_synced, user_id,
    CASE WHEN started_at > 0 THEN started_at ELSE unixepoch() END
FROM sync_log;

DROP TABLE sync_log;

ALTER TABLE sync_log_new RENAME TO sync_log;

CREATE INDEX IF NOT EXISTS idx_sync_log_user ON sync_log(user_id);

CREATE TABLE IF NOT EXISTS investment_performance_new (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    security_id TEXT NOT NULL DEFAULT '',
    ticker TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL DEFAULT '',
    date TEXT NOT NULL DEFAULT '',
    return_percent REAL NOT NULL DEFAULT 0,
    value REAL NOT NULL DEFAULT 0,
    synced_at INTEGER NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO investment_performance_new (id, security_id, ticker, name, date, return_percent, value, synced_at, user_id, created_at)
SELECT id, security_id, ticker, name, date, return_percent, value, synced_at, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM investment_performance;

DROP TABLE investment_performance;

ALTER TABLE investment_performance_new RENAME TO investment_performance;

CREATE UNIQUE INDEX IF NOT EXISTS idx_inv_perf_security_date ON investment_performance(user_id, security_id, date);

CREATE TABLE IF NOT EXISTS asset_liability_snapshots_new (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    month TEXT NOT NULL DEFAULT '',
    assets REAL NOT NULL DEFAULT 0,
    liabilities REAL NOT NULL DEFAULT 0,
    net_worth REAL NOT NULL DEFAULT 0,
    synced_at INTEGER NOT NULL DEFAULT 0,
    investments REAL NOT NULL DEFAULT 0,
    user_id TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

INSERT INTO asset_liability_snapshots_new (id, month, assets, liabilities, net_worth, synced_at, investments, user_id, created_at)
SELECT id, month, assets, liabilities, net_worth, synced_at, investments, user_id,
    CASE WHEN synced_at > 0 THEN synced_at ELSE unixepoch() END
FROM asset_liability_snapshots;

DROP TABLE asset_liability_snapshots;

ALTER TABLE asset_liability_snapshots_new RENAME TO asset_liability_snapshots;

CREATE UNIQUE INDEX IF NOT EXISTS idx_al_snapshots_month ON asset_liability_snapshots(user_id, month);

CREATE TABLE IF NOT EXISTS user_config_new (
    id TEXT NOT NULL UNIQUE DEFAULT (gen_ulid()),
    user_id TEXT NOT NULL,
    key TEXT NOT NULL,
    value TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch()),
    PRIMARY KEY (user_id, key)
);

INSERT INTO user_config_new (id, user_id, key, value, created_at)
SELECT gen_ulid(), user_id, key, value, unixepoch()
FROM user_config;

DROP TABLE user_config;

ALTER TABLE user_config_new RENAME TO user_config;
