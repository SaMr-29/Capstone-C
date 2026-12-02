# Bank360 Data Engineering Project

End-to-end banking analytics data warehouse and ELT pipeline built on **Snowflake**, **dbt**, and **Streamlit in Snowflake**, using synthetic, anonymized banking data (`Customers`, `Accounts`, `Transactions`, `Loans`, `Branches`).

---

## 1. Domain & Business Objectives

- **Customer 360 View**: Demographics, account balances, product holdings, loan exposure, and CLV value segmentation.
- **Transaction Trends**: Monthly transaction volume and INR value across `Deposit`, `Withdrawal`, `Transfer` types and `ATM`, `Branch`, `Online`, `Mobile` channels.
- **Fraud Indicators**: Rule-based risk flagging (`amount_spike`, `very_large_amount`, `burst_activity`, `odd_hour`) with Low/Medium/High risk scoring.
- **Loan Performance**: Principal repayment ratio, overdue aging buckets (`Current`, `1-30 Days`, `31-90 Days`, `90+ Days`), and delinquency rate.
- **Branch Performance**: Account base, deposit balances, transaction activity, loan portfolio size, and branch delinquency rate.

---

## 2. Architecture & Data Flow

```text
Synthetic CSVs (Batch 1 + Batch 2)
   │  (SnowSQL PUT / Snowsight Upload)
   ▼
@BANK360.RAW.STG_BANK360_RAW (Internal Stage, FF_BANK360_CSV)
   │  COPY INTO + SP_LOAD_RAW_FROM_STAGE -> AUDIT_LOG
   │  Automated via TSK_DAILY_RAW_LOAD
   ▼
BANK360.RAW (raw_customers, raw_accounts, raw_transactions, raw_loans, raw_branches)
   │
   ▼  dbt build (dbt-snowflake + dbt_utils)
BANK360.STAGING       ──► stg_customers, stg_accounts, stg_transactions, stg_loans, stg_branches
BANK360.SNAPSHOTS     ──► snap_customers (segment, city), snap_accounts (account_type, status)
BANK360.INTERMEDIATE  ──► int_customer_value, int_transaction_risk, int_loan_performance, int_branch_metrics
BANK360.MARTS         ──► dim_customers, dim_accounts, dim_branches, fct_transactions, fct_loans
   │
   ▼
Streamlit in Snowflake (BANK360_ANALYTICS) / Power BI (optional)
```

---

## 3. Entity-Relationship Diagram (ERD)

```mermaid
erDiagram
    CUSTOMERS ||--o{ ACCOUNTS : "owns"
    CUSTOMERS ||--o{ LOANS : "borrows"
    BRANCHES ||--o{ ACCOUNTS : "manages"
    BRANCHES ||--o{ LOANS : "originates"
    ACCOUNTS ||--o{ TRANSACTIONS : "records"

    CUSTOMERS {
        varchar customer_id PK
        varchar name
        date date_of_birth
        varchar city
        varchar segment
        date registration_date
    }
    BRANCHES {
        varchar branch_id PK
        varchar name
        varchar city
        varchar manager
        date opening_date
    }
    ACCOUNTS {
        varchar account_id PK
        varchar customer_id FK
        varchar branch_id FK
        varchar account_type
        number balance
        date open_date
        varchar status
    }
    TRANSACTIONS {
        varchar transaction_id PK
        varchar account_id FK
        varchar type
        number amount
        timestamp_ntz timestamp
        varchar channel
    }
    LOANS {
        varchar loan_id PK
        varchar customer_id FK
        varchar branch_id FK
        varchar loan_type
        number principal
        number tenure_months
        number interest_rate
        number amount_repaid
        number days_overdue
        varchar status
        date disbursement_date
    }
```

See [docs/erd.md](docs/erd.md) and [docs/data_dictionary.md](docs/data_dictionary.md) for full details.

---

## 4. Repository Structure

```text
Capstone-C-main/
├── README.md
├── .gitignore
├── bank360_dataset/
│   └── bank360_dataset/
│       ├── generate_bank360.py          # Repeatable seeded synthetic data generator (Batch 1 & 2)
│       ├── profile_bank360.py           # Pre-load data profiling & integrity checks
│       ├── README.md
│       └── data/
│           ├── batch1/                  # Initial load CSVs (5 entities)
│           ├── batch2/                  # Incremental delta refresh CSVs (5 entities)
│           ├── profiling_report_batch1.md
│           ├── profiling_report_batch2.md
│           ├── _ground_truth/           # Fraud & snapshot verification labels (do not load)
│           └── _state/                  # Generator state for future batches (do not load)
├── snowflake/
│   ├── 01_setup_roles_wh_db.sql         # ROLE_BANK360_ENG, ROLE_BANK360_ANALYST, WH_BANK360_XS, BANK360 DB & schemas
│   ├── 02_file_formats_stage_raw_tables.sql # FF_BANK360_CSV, STG_BANK360_RAW, RAW_* tables
│   ├── 03_load_batch1_copy_into.sql     # Batch 1 COPY INTO load
│   ├── 04_stored_proc_and_audit.sql     # AUDIT_LOG & SP_LOAD_RAW_FROM_STAGE
│   ├── 05_time_travel_and_clone.sql     # Time Travel recovery & Zero-Copy Clone demo
│   └── 06_tasks_and_monitoring.sql      # TSK_DAILY_RAW_LOAD, snapshot checks & credit monitoring
├── dbt_bank360/
│   ├── dbt_project.yml
│   ├── packages.yml                     # dbt-labs/dbt_utils
│   ├── profiles.yml.example
│   ├── macros/generate_schema_name.sql
│   ├── models/
│   │   ├── staging/                     # sources.yml, staging.yml, stg_* models
│   │   ├── intermediate/                # intermediate.yml, int_* models
│   │   └── marts/                       # marts.yml, dim_* & fct_* models
│   ├── snapshots/                       # snap_customers, snap_accounts
│   └── tests/                           # 4 custom business-rule SQL tests
├── streamlit_app/
│   ├── streamlit_app.py                 # 4-page Streamlit in Snowflake app
│   └── environment.yml
└── docs/
    ├── erd.md
    ├── data_dictionary.md
    └── architecture_and_runbook.md      # Complete execution & verification guide
```

---

## 5. Quickstart

Follow the full step-by-step instructions in [docs/architecture_and_runbook.md](docs/architecture_and_runbook.md):
1. Execute `snowflake/01` through `snowflake/04` in Snowsight / SnowSQL and load `batch1` CSVs.
2. Run `snowflake/05_time_travel_and_clone.sql` to demonstrate Time Travel and zero-copy cloning.
3. Configure `~/.dbt/profiles.yml` from `dbt_bank360/profiles.yml.example`, then run `dbt deps && dbt build && dbt docs generate`.
4. Deploy `streamlit_app/streamlit_app.py` in **Snowsight → Projects → Streamlit** pointing to `BANK360.MARTS`.
5. Upload `batch2` CSVs to `@STG_BANK360_RAW/batch2/`, run `TSK_DAILY_RAW_LOAD` / `SP_LOAD_RAW_FROM_STAGE('batch2')`, run `dbt build`, and verify SCD Type 2 changes in `BANK360.SNAPSHOTS` plus monitoring metrics in `snowflake/06_tasks_and_monitoring.sql`.
