# Bank360 – Banking Analytics Data Engineering Project

Snowflake + dbt + Streamlit-in-Snowflake pipeline on synthetic banking data (customers, accounts, transactions, loans, branches).

![Data flow](docs/architecture.png)

## 1. Deliverables map

| Brief deliverable | Where |
|---|---|
| 1. Datasets + generation method | `data/batch1`, `data/batch2`, `data_generation/` (see `data_generation/README.md`) |
| 2. Snowflake scripts | `snowflake/01…09_*.sql` |
| 3. dbt project | `dbt_bank360/` |
| 4. Dashboard | `streamlit/streamlit_app.py` |
| 5. Documentation | this README, `docs/erd.png` (+ `erd.dot`), `docs/data_dictionary.md`, `docs/architecture.png` |

## 2. Project structure

```
bank360_project/
├── data_generation/
│   ├── generate_bank360.py        # seeded generator: --batch 1 (2025) / --batch 2 (Jan 2026)
│   ├── profile_bank360.py         # pre-load profiling + ~30 integrity/realism checks
│   └── README.md                  # dataset design, volumes, fraud patterns, assumptions
├── data/
│   ├── batch1/*.csv, batch2/*.csv # files to load      profiling_report_batch{1,2}.md
│   ├── _ground_truth/             # NOT loaded: fraud labels, batch 2 change log, data-quality manifest
│   └── _state/                    # NOT loaded: generator state for the next batch
├── snowflake/
│   ├── 01_setup_roles_warehouse_database.sql   ROLE_ENGINEER, ROLE_ANALYST, WH_BANK360, BANK360 + 4 schemas, grants
│   ├── 02_file_formats_stage_raw_tables.sql    FF_BANK360_CSV, STG_BANK360, RAW tables, AUDIT_LOG, LOAD_CONFIG
│   ├── 03_sp_load_raw.sql                      SP_LOAD_RAW (Snowflake Scripting): COPY INTO, error handling, audit
│   ├── 04_tasks.sql                            TSK_LOAD_RAW_DAILY (02:00 IST)
│   ├── 05_put_files.sql                        SnowSQL PUT of a batch to the stage
│   ├── 06_load_and_verify.sql                  load, row counts, rejects, idempotency, role checks
│   ├── 07_time_travel_and_clone.sql            Time Travel query + zero-copy clone, and how they are used here
│   ├── 08_monitoring.sql                       task history, query history, credits used
│   └── 09_verify_snapshots.sql                 proof that batch 2 changes were captured
├── dbt_bank360/
│   ├── dbt_project.yml, packages.yml (dbt_utils), profiles.yml.example
│   ├── macros/                    canonicalize, portable helpers, generate_schema_name
│   ├── models/staging/            sources.yml + stg_customers, stg_accounts, stg_transactions, stg_loans, stg_branches
│   ├── models/intermediate/       int_customer_value, int_transaction_risk, int_loan_performance, int_branch_metrics
│   ├── models/marts/              dim_customers, dim_accounts, dim_branches, fct_transactions, fct_loans
│   ├── snapshots/                 snap_customers (segment, city), snap_accounts (account_type, status)
│   └── tests/                     5 custom business-rule tests
├── streamlit/                     streamlit_app.py, environment.yml
├── scripts/
│   ├── run_pipeline.py            PUT → SP_LOAD_RAW → dbt build → failure report
│   ├── local_test_duckdb.py       run the whole dbt project locally on DuckDB (no Snowflake)
│   └── generate_data_dictionary.py
└── docs/                          erd.png/.dot, architecture.png/.dot, data_dictionary.md
```

## 3. How to run it (in this order)

**Prerequisites:** Snowflake trial account, SnowSQL, Python 3.10+, `pip install dbt-snowflake`.

**Step 1 – Snowflake objects** (Snowsight worksheet, as ACCOUNTADMIN for the first script)
Run `01`, then `02`, `03`, `04` in order. `04` creates the daily task and resumes it.

**Step 2 – SnowSQL connection**
Add to `~/.snowsql/config`:
```
[connections.bank360]
accountname = <orgname>-<account>      # or locator.region
username = <your user>
password = <your password>
```

**Step 3 – Stage and load batch 1**
```bash
python scripts/run_pipeline.py --batch 1 --skip-dbt     # PUT files, CALL SP_LOAD_RAW, print the audit rows
```
(or run `05_put_files.sql` with SnowSQL, then `06_load_and_verify.sql` in Snowsight). Expected RAW counts after batch 1: 5,025 / 8,169 / 262,895 / 1,045 / 25 (customers / accounts / transactions / loans / branches, duplicates included).

**Step 4 – dbt**
```bash
cp dbt_bank360/profiles.yml.example ~/.dbt/profiles.yml
export SNOWFLAKE_ACCOUNT=...  SNOWFLAKE_USER=...  SNOWFLAKE_PASSWORD=...     # PowerShell: $env:SNOWFLAKE_ACCOUNT="..."
cd dbt_bank360 && dbt deps && dbt build        # models + tests + snapshots together
dbt docs generate && dbt docs serve            # documentation site with lineage
```
Or run Steps 3–4 in one go with `python scripts/run_pipeline.py --batch 1`. When a test fails, dbt skips every model downstream of it, so marts built on bad data are not rebuilt; `run_pipeline.py` lists the failures and exits 1.

**Step 5 – Dashboard**
Snowsight → Projects → Streamlit → + Streamlit App → database `BANK360`, schema `MARTS`, warehouse `WH_BANK360`. Paste `streamlit/streamlit_app.py`, and in the app's Packages panel add `streamlit` (1.35 or any available version) — or use `environment.yml`. To let analysts open it: `GRANT USAGE ON STREAMLIT BANK360.MARTS.<app_name> TO ROLE ROLE_ANALYST;`

**Step 6 – Refresh simulation (batch 2)**
1. Note the time (for Time Travel), then `python scripts/run_pipeline.py --batch 2` (or wait for the 02:00 task, then run `dbt build`).
2. Expected RAW counts: 5,251 / 8,562 / 287,125 / 2,014 / 28.
3. Run `snowflake/09_verify_snapshots.sql`: expect **100 customers and 122 accounts** with a superseded version (matches `data/_ground_truth/change_log_batch2.csv`).
4. Refresh the Streamlit app to see the new month.

**Step 7 – Monitoring and Time Travel / clone**
`08_monitoring.sql` (task history, query history, credits) and `07_time_travel_and_clone.sql`.

## 4. Key design choices

- **RAW is VARCHAR + metadata** (`_source_file`, `_file_row_number`, `_loaded_at`), so bad values never block a load and dbt can pick the latest file per key.
- **Latest batch wins** in staging: the batch number is parsed from the file name. A changed customer in batch 2 replaces the batch 1 row; the snapshot keeps both versions.
- **Dedupe and cleaning** in staging: whitespace/casing (`canonicalize` macro), NULL city → `Unknown`, duplicate keys removed, types cast with `try_cast`.
- **Fraud rules** are dbt vars (`dbt_project.yml`): amount > 10× customer average, amount ≥ ₹5,00,000, ≥ 5 transactions in 10 minutes on one account, hour < 5. Risk: High = burst or 2+ flags; Medium = 1 flag; Low = none.
- **Customer value proxy**: `0.7 × percentile(total_balance) + 0.3 × percentile(transactions_per_month)`; High ≥ 0.8, Medium ≥ 0.4. It is a proxy, not a financial CLV.
- **Loan metrics**: `repayment_ratio = amount_repaid / principal` (principal repaid, 0–1); overdue buckets current / 1-30 / 31-90 / 90+; delinquency rate = open loans with days_overdue > 0 / open loans; status Defaulted above 180 days.
- **Snapshots live in MARTS** (the brief lists four schemas only). `dbt_valid_from` is the dbt run time, not the business date of the change.
- **Roles**: `ROLE_ENGINEER` owns everything (read/write); `ROLE_ANALYST` has USAGE on `WH_BANK360` and SELECT (current and future tables) on MARTS only.
- **Cost control**: X-Small, 60 s auto-suspend, resource monitor `RM_BANK360` (10 credits, trial safety net).

## 5. What has and has not been tested

| Part | Status |
|---|---|
| Data generation + profiling | Run; all checks pass; same seed gives identical files |
| dbt project (14 models, 2 snapshots, 124 data tests) | **Run with the real dbt (1.12) on DuckDB** against both batches: all 140 nodes succeed; snapshots captured exactly 100 customer and 122 account changes. Reproduce with `python scripts/local_test_duckdb.py` |
| Streamlit app | All 4 pages run with and without filters against the DuckDB marts, using a mocked Snowflake session |
| Snowflake SQL (`snowflake/*.sql`), `SP_LOAD_RAW`, task, `run_pipeline.py`, Snowflake-specific dbt macros | **Written but not executed** – no Snowflake account was available here. Expect to fix small things on first run (see below) |

Things most likely to need a tweak on first run in Snowflake: account identifier format in SnowSQL/dbt; `GRANT … TO USER` in script 01 if your username has special characters; a Streamlit package version in the Snowsight package picker; `INITCAP` casing of names like D'Souza (cosmetic; the DuckDB test renders it "D'souza").

dbt 1.10+ prints a `MissingArgumentsPropertyInGenericTestDeprecation` warning for the generic tests. It is only a warning; the current syntax works on every dbt version.

## 6. Documentation

- ERD: `docs/erd.png` (source: `docs/erd.dot`, regenerate with `dot -Tpng docs/erd.dot -o docs/erd.png`)
- Data dictionary: `docs/data_dictionary.md` (generated from the dbt YAML by `scripts/generate_data_dictionary.py`)
- Lineage + column docs: `dbt docs generate && dbt docs serve`
- Dataset method, volumes, fraud patterns and assumptions: `data_generation/README.md`
