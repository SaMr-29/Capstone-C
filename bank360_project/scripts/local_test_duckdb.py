#!/usr/bin/env python3
"""
Local end-to-end test WITHOUT Snowflake: loads the CSVs into DuckDB tables that look exactly like the Snowflake RAW
tables, then runs the real dbt project (`dbt deps`, `dbt build`) for batch 1 and batch 2 and checks the result.

    pip install dbt-core dbt-duckdb duckdb
    python scripts/local_test_duckdb.py            # batch 1 + batch 2
    python scripts/local_test_duckdb.py --batches 1

What it proves: the models, tests and snapshots work and the batch 2 refresh is captured by the snapshots.
What it does not prove: Snowflake-specific behaviour (SP_LOAD_RAW, tasks, roles, warehouse sizing).
"""
import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import duckdb
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
DBT_DIR = ROOT / "dbt_bank360"
RAW_COLS = {   # same columns and order as snowflake/02_file_formats_stage_raw_tables.sql
    "customers": ["customer_id", "name", "date_of_birth", "city", "segment", "registration_date"],
    "accounts": ["account_id", "customer_id", "branch_id", "account_type", "balance", "open_date", "status"],
    "transactions": ["transaction_id", "account_id", "txn_type", "amount", "txn_timestamp", "channel"],
    "loans": ["loan_id", "customer_id", "branch_id", "loan_type", "principal", "tenure_months", "interest_rate",
              "amount_repaid", "days_overdue", "status", "disbursement_date"],
    "branches": ["branch_id", "name", "city", "manager", "opening_date"],
}


def load_batch(db_path, data_dir, batch):
    con = duckdb.connect(str(db_path))
    con.execute("create schema if not exists raw")
    for ent, cols in RAW_COLS.items():
        ddl = ", ".join(f"{c} varchar" for c in cols)
        con.execute(f"create table if not exists raw.{ent} ({ddl}, _source_file varchar, _file_row_number bigint, _loaded_at timestamp)")
        rel = f"batch{batch}/{ent}_batch{batch}.csv"           # same value Snowflake gives in METADATA$FILENAME
        con.execute(f"insert into raw.{ent} select *, ?, row_number() over (), current_timestamp "
                    f"from read_csv(?, header=true, all_varchar=true)", [rel, str(data_dir / rel)])
        n = con.execute(f"select count(*) from raw.{ent} where _source_file = ?", [rel]).fetchone()[0]
        print(f"  loaded RAW.{ent:13s} {n:>8,d} rows from {rel}")
    con.close()


def dbt(profile_dir, *args):
    cmd = ["dbt", *args, "--project-dir", str(DBT_DIR), "--profiles-dir", str(profile_dir), "--target", "local"]
    print("  $", " ".join(cmd[:3]), "...")
    r = subprocess.run(cmd, cwd=DBT_DIR, capture_output=True, text=True)
    tail = [l for l in r.stdout.splitlines() if l.strip()][-8:]
    print("\n".join("    " + l for l in tail))
    if r.returncode != 0:
        print(r.stdout[-6000:], r.stderr[-2000:])
    return r.returncode


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--batches", type=int, default=2)
    ap.add_argument("--data", default=str(ROOT / "data"))
    a = ap.parse_args()
    data_dir = Path(a.data)
    db_path = DBT_DIR / "local_bank360.duckdb"
    db_path.unlink(missing_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / "profiles.yml").write_text(
            f"bank360:\n  target: local\n  outputs:\n    local:\n      type: duckdb\n      path: {db_path}\n      threads: 4\n")
        if dbt(tmp, "deps") != 0:
            sys.exit("dbt deps failed")
        failed = False
        for b in range(1, a.batches + 1):
            print(f"\n=== batch {b} ===")
            load_batch(db_path, data_dir, b)
            failed |= dbt(tmp, "build") != 0
            con = duckdb.connect(str(db_path), read_only=True)
            q = lambda s: con.execute(s).fetchone()[0]
            print(f"  dim_customers={q('select count(*) from marts.dim_customers'):,} dim_accounts={q('select count(*) from marts.dim_accounts'):,} "
                  f"fct_transactions={q('select count(*) from marts.fct_transactions'):,} fct_loans={q('select count(*) from marts.fct_loans'):,} "
                  f"dim_branches={q('select count(*) from marts.dim_branches'):,}")
            print(f"  snapshot versions: snap_customers={q('select count(*) from marts.snap_customers'):,} "
                  f"(superseded {q('select count(*) from marts.snap_customers where dbt_valid_to is not null'):,}), "
                  f"snap_accounts={q('select count(*) from marts.snap_accounts'):,} "
                  f"(superseded {q('select count(*) from marts.snap_accounts where dbt_valid_to is not null'):,})")
            con.close()
        gt = data_dir / "_ground_truth" / "change_log_batch2.csv"
        if a.batches >= 2 and gt.exists():
            log = pd.read_csv(gt)
            exp_c = log[log.entity == "customer"].entity_id.nunique()
            exp_a = log[log.entity == "account"].entity_id.nunique()
            con = duckdb.connect(str(db_path), read_only=True)
            got_c = con.execute("select count(*) from marts.snap_customers where dbt_valid_to is not null").fetchone()[0]
            got_a = con.execute("select count(*) from marts.snap_accounts where dbt_valid_to is not null").fetchone()[0]
            print(f"\nSnapshot check vs change_log_batch2.csv: customers {got_c}/{exp_c}, accounts {got_a}/{exp_a}")
            failed |= (got_c != exp_c) or (got_a != exp_a)
    print("\nRESULT:", "FAILED" if failed else "ALL GOOD")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
