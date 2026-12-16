package mmoney

import (
	"slices"
	"strings"
	"testing"
	"time"
)

const idsCreatedAtMigration = "20261215-230641-000"

// Every synced row kept before the migration keeps everything it had and was
// made when it was synced (a sync when it started); a row never synced, and
// a setting, which keeps no time, at the migration. Settings gain a ULID.
// The transaction search still finds every transaction and forgets a
// deleted one.
func TestIDsCreatedAtMigration_KeepsRowsAndStampsThem(t *testing.T) {
	db := openMigratedDB(t, idsCreatedAtMigration)
	for _, q := range []string{
		`INSERT INTO accounts (id, user_id, display_name, synced_at) VALUES ('acc-1', 'alice', 'Checking', 1700000001)`,
		`INSERT INTO accounts (id, user_id, display_name) VALUES ('acc-2', 'alice', 'Never synced')`,
		`INSERT INTO transactions (id, user_id, date, amount, merchant, category, notes, synced_at) VALUES ('tx-1', 'alice', '2026-06-01', -12, 'Wombat Bakery', 'Food', 'bread', 1700000002)`,
		`INSERT INTO transactions (id, user_id, date, amount, merchant, synced_at) VALUES ('tx-2', 'alice', '2026-06-02', -5, 'Otter Cafe', 1700000003)`,
		`INSERT INTO categories (id, user_id, name, synced_at) VALUES ('cat-1', 'alice', 'Food', 1700000004)`,
		`INSERT INTO budgets (id, user_id, category_id, month, planned, synced_at) VALUES ('bud-1', 'alice', 'cat-1', '2026-06', 100, 1700000005)`,
		`INSERT INTO recurring_transactions (id, user_id, merchant, synced_at) VALUES ('rec-1', 'alice', 'Gym', 1700000006)`,
		`INSERT INTO investments (id, user_id, ticker, synced_at) VALUES ('inv-1', 'alice', 'VTI', 1700000007)`,
		`INSERT INTO account_snapshots (user_id, date, balance, synced_at) VALUES ('alice', '2026-06-01', 900, 1700000008)`,
		`INSERT INTO credit_scores (user_id, date, score, synced_at) VALUES ('alice', '2026-06-01', 780, 1700000009)`,
		`INSERT INTO sync_log (user_id, started_at, completed_at, status) VALUES ('alice', 1700000010, 1700000011, 'ok')`,
		`INSERT INTO investment_performance (user_id, security_id, date, return_percent, synced_at) VALUES ('alice', 'sec-1', '2026-06-01', 3.5, 1700000012)`,
		`INSERT INTO asset_liability_snapshots (user_id, month, assets, synced_at) VALUES ('alice', '2026-06', 1000, 1700000013)`,
		`INSERT INTO user_config (user_id, key, value) VALUES ('alice', 'vault_credential_id', 'cred-1')`,
	} {
		if _, err := db.Exec(q); err != nil {
			t.Fatalf("%s: %v", q, err)
		}
	}
	tables := []string{"accounts", "transactions", "categories", "budgets", "recurring_transactions", "investments", "account_snapshots", "credit_scores", "sync_log", "investment_performance", "asset_liability_snapshots", "user_config"}
	columns := map[string]string{}
	before := map[string][]string{}
	for _, table := range tables {
		cols := rowsOf(t, db, `SELECT name FROM pragma_table_info('`+table+`') ORDER BY cid`)
		columns[table] = `SELECT ` + strings.Join(cols, ", ") + ` FROM ` + table + ` ORDER BY ` + cols[0]
		before[table] = rowsOf(t, db, columns[table])
	}

	start := time.Now().UTC().Unix()
	migrateBetween(t, db, idsCreatedAtMigration, "")
	end := time.Now().UTC().Unix()

	for _, table := range tables {
		if after := rowsOf(t, db, columns[table]); !slices.Equal(before[table], after) {
			t.Errorf("%s changed: %v, were %v", table, after, before[table])
		}
	}
	migrated := func(table, key, row string) int64 {
		s := stamps(t, db, table, key)[row]
		if s.createdAt < start || s.createdAt > end {
			t.Fatalf("%s %s, with no time of its own, made at %d, want the migration's %d..%d", table, row, s.createdAt, start, end)
		}
		return s.createdAt
	}
	requireStamps(t, db, "accounts", "id", map[string]int64{"acc-1": 1700000001, "acc-2": migrated("accounts", "id", "acc-2")})
	requireStamps(t, db, "transactions", "id", map[string]int64{"tx-1": 1700000002, "tx-2": 1700000003})
	requireStamps(t, db, "categories", "id", map[string]int64{"cat-1": 1700000004})
	requireStamps(t, db, "budgets", "id", map[string]int64{"bud-1": 1700000005})
	requireStamps(t, db, "recurring_transactions", "id", map[string]int64{"rec-1": 1700000006})
	requireStamps(t, db, "investments", "id", map[string]int64{"inv-1": 1700000007})
	requireStamps(t, db, "account_snapshots", "id", map[string]int64{"1": 1700000008})
	requireStamps(t, db, "credit_scores", "id", map[string]int64{"1": 1700000009})
	requireStamps(t, db, "sync_log", "id", map[string]int64{"1": 1700000010})
	requireStamps(t, db, "investment_performance", "id", map[string]int64{"1": 1700000012})
	requireStamps(t, db, "asset_liability_snapshots", "id", map[string]int64{"1": 1700000013})
	requireStamps(t, db, "user_config", "key", map[string]int64{"vault_credential_id": migrated("user_config", "key", "vault_credential_id")})
	if got := rowsOf(t, db, `SELECT typeof(id) FROM account_snapshots UNION ALL SELECT typeof(id) FROM credit_scores UNION ALL SELECT typeof(id) FROM sync_log UNION ALL SELECT typeof(id) FROM investment_performance UNION ALL SELECT typeof(id) FROM asset_liability_snapshots`); !slices.Equal(got, []string{"integer", "integer", "integer", "integer", "integer"}) {
		t.Fatalf("tables keyed by a number keep it: %v", got)
	}

	requireNewRowStamped(t, db, "accounts", "id", "acc-3", `INSERT INTO accounts (id, user_id) VALUES ('acc-3', 'alice')`)
	requireNewRowStamped(t, db, "transactions", "id", "tx-3", `INSERT INTO transactions (id, user_id, merchant) VALUES ('tx-3', 'alice', 'Wombat Books')`)
	requireNewRowStamped(t, db, "categories", "id", "cat-2", `INSERT INTO categories (id, user_id) VALUES ('cat-2', 'alice')`)
	requireNewRowStamped(t, db, "budgets", "id", "bud-2", `INSERT INTO budgets (id, user_id, month) VALUES ('bud-2', 'alice', '2026-07')`)
	requireNewRowStamped(t, db, "recurring_transactions", "id", "rec-2", `INSERT INTO recurring_transactions (id, user_id) VALUES ('rec-2', 'alice')`)
	requireNewRowStamped(t, db, "investments", "id", "inv-2", `INSERT INTO investments (id, user_id) VALUES ('inv-2', 'alice')`)
	requireNewRowStamped(t, db, "account_snapshots", "id", "2", `INSERT INTO account_snapshots (user_id, date) VALUES ('alice', '2026-06-02')`)
	requireNewRowStamped(t, db, "credit_scores", "id", "2", `INSERT INTO credit_scores (user_id, date) VALUES ('alice', '2026-06-02')`)
	requireNewRowStamped(t, db, "sync_log", "id", "2", `INSERT INTO sync_log (user_id, status) VALUES ('alice', 'running')`)
	requireNewRowStamped(t, db, "investment_performance", "id", "2", `INSERT INTO investment_performance (user_id, security_id, date) VALUES ('alice', 'sec-2', '2026-06-01')`)
	requireNewRowStamped(t, db, "asset_liability_snapshots", "id", "2", `INSERT INTO asset_liability_snapshots (user_id, month) VALUES ('alice', '2026-07')`)
	requireNewRowStamped(t, db, "user_config", "key", "theme", `INSERT INTO user_config (user_id, key, value) VALUES ('alice', 'theme', 'dark')`)

	found := func(word string) []string {
		return rowsOf(t, db, `SELECT t.id FROM transactions t JOIN transactions_fts ON t.rowid = transactions_fts.rowid WHERE transactions_fts MATCH '`+word+`' ORDER BY t.id`)
	}
	if got := found("wombat"); !slices.Equal(got, []string{"tx-1", "tx-3"}) {
		t.Fatalf("search for wombat after the migration: %v", got)
	}
	if got := found("otter"); !slices.Equal(got, []string{"tx-2"}) {
		t.Fatalf("search for otter after the migration: %v", got)
	}
	if _, err := db.Exec(`DELETE FROM transactions WHERE id = 'tx-1'`); err != nil {
		t.Fatal(err)
	}
	if got := found("wombat"); !slices.Equal(got, []string{"tx-3"}) {
		t.Fatalf("search for wombat after deleting tx-1: %v", got)
	}
}
