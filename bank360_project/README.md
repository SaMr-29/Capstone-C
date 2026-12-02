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

# BANK360 – Banking Analytics & Data Engineering Project

**Data entities:** Customers, Accounts, Branches, Loans and Transactions.

This project demonstrates an end-to-end banking analytics and data engineering pipeline using Python, Snowflake, SnowSQL, dbt and Streamlit.

The project includes:

- Batch 1 and Batch 2 CSV data ingestion.
- Snowflake database, schemas, roles, warehouse, stages and RAW tables.
- Automated data loading using Python and SnowSQL.
- Data transformation using dbt.
- dbt snapshots and data quality tests.
- Interactive Streamlit dashboard.
- Batch comparison, Time Travel, cloning and monitoring.
- GitHub version control.

---

# PART 1 – PROJECT SETUP

## Step 1: Clone the GitHub repository

**Where:** VS Code Terminal (PowerShell)

```powershell
git clone https://github.com/SaMr-29/Capstone-C.git
cd Capstone-C
cd bank360_project
```

**Purpose:**

- `git clone` downloads the project repository from GitHub.
- `cd Capstone-C` enters the cloned repository.
- `cd bank360_project` enters the main project folder.

## Step 2: Create and activate Python virtual environment

**Where:** PowerShell, inside `bank360_project`

Create the virtual environment:

```powershell
python -m venv .venv
```

**Purpose:** Creates an isolated Python environment for the project. This command does not activate it.

Activate the environment:

```powershell
.\.venv\Scripts\Activate.ps1
```

**Purpose:** Activates the virtual environment.

The terminal should show `(.venv)` at the beginning of the prompt.

**Note:** You only need to create the virtual environment once. Whenever you open a new terminal, activate it again.

## Step 3: Install Python dependencies

**Where:** PowerShell, inside `bank360_project`, with `.venv` activated.

```powershell
pip install -r requirements.txt
```

**Purpose:** Installs the Python packages required by the project.

## Step 4: Check project files and CSV datasets

**Where:** VS Code Explorer

Check that the project contains these folders:

```text
bank360_project/
├── data/
├── scripts/
├── snowflake/
├── dbt_bank360/
├── streamlit/
└── requirements.txt
```

The data folder contains the CSV files for Batch 1 and Batch 2:

```text
data/
├── batch1/
│   ├── accounts_batch1.csv
│   ├── branches_batch1.csv
│   ├── customers_batch1.csv
│   ├── loans_batch1.csv
│   └── transactions_batch1.csv
│
└── batch2/
    ├── accounts_batch2.csv
    ├── branches_batch2.csv
    ├── customers_batch2.csv
    ├── loans_batch2.csv
    └── transactions_batch2.csv
```

**Purpose:** These CSV files are the source data loaded into Snowflake.

---

# PART 2 – SNOWFLAKE INITIAL SETUP

## Step 5: Open Snowflake Snowsight

1. Log in to Snowflake Snowsight.
2. Go to **Projects → Worksheets**.
3. Create a new SQL worksheet.
4. Open VS Code and navigate to `bank360_project/snowflake/`.

**Important:** For the initial setup, open each SQL file in VS Code, copy its complete contents, paste them into a Snowsight worksheet and execute the SQL statements.

Do not copy only selected portions of the files.

## Step 6: Create roles, warehouse and database

**File to open in VS Code:**

`01_setup_roles_warehouse_database.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

1. Open the file in VS Code.
2. Copy the entire contents.
3. Go to the Snowsight worksheet.
4. Paste the SQL code.
5. Execute the statements.

**Purpose:** Creates the Snowflake roles, warehouse, database and required access.

Project resources:

| Resource            | Name          |
| ------------------- | ------------- |
| Database            | BANK360       |
| Warehouse           | WH_BANK360    |
| Engineer role       | ROLE_ENGINEER |
| Raw schema          | RAW           |
| Staging schema      | STAGING       |
| Intermediate schema | INTERMEDIATE  |
| Marts schema        | MARTS         |

## Step 7: Create file formats, stage and RAW tables

**File:**

`02_file_formats_stage_raw_tables.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

1. Open the file in VS Code.
2. Copy the entire SQL file.
3. Paste it into a new Snowsight worksheet.
4. Execute the statements.

**Purpose:**

- Creates the CSV file format.
- Creates the Snowflake internal stage.
- Creates the RAW tables for customers, accounts, branches, loans and transactions.

## Step 8: Create the RAW loading stored procedure

**File:**

`03_sp_load_raw.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

Copy the complete SQL file, paste it into a new worksheet and execute it.

**Purpose:** Creates the stored procedure `SP_LOAD_RAW`, which loads staged CSV files into the RAW tables.

## Step 9: Configure Snowflake tasks

**File:**

`04_tasks.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

Copy the entire SQL file, paste it into a new worksheet and execute it.

**Purpose:** Creates the Snowflake task configuration used by the project.

---

# PART 3 – SNOWSQL INSTALLATION AND CONFIGURATION

SnowSQL is required to connect to Snowflake and execute SQL commands from PowerShell. If it is not already installed, follow these steps.

## Step 10: Check whether SnowSQL is installed

**Where:** PowerShell

Run:

```powershell
snowsql -v
```

- If a version number appears, SnowSQL is already installed. Skip to Step 14.
- If PowerShell reports that `snowsql` is not recognized, proceed with the installation.

## Step 11: Download SnowSQL

1. Open the official [Snowflake SnowSQL Download Page](https://developers.snowflake.com/snowsql/).
2. Find the Windows installer (`.msi`).
3. Download the installer to your computer.

## Step 12: Install SnowSQL

1. Open your Downloads folder.
2. Double-click the downloaded `.msi` installer.
3. Follow the installation wizard.
4. Complete the installation.

## Step 13: Verify the installation

Close PowerShell and open a new PowerShell window.

Run:

```powershell
snowsql -v
```

This displays the installed SnowSQL version.

If PowerShell still reports that the command is not recognized, restart your terminal or computer and try again.

## Step 14: Create the SnowSQL configuration file

**Where:** PowerShell

Run these commands:

```powershell
New-Item -ItemType Directory -Force "$HOME\.snowsql"
New-Item -ItemType File -Force "$HOME\.snowsql\config"
notepad "$HOME\.snowsql\config"
```

**What these commands do:**

- Create the `.snowsql` configuration folder if it does not exist.
- Create the `config` file if it does not exist.
- Open the configuration file in Notepad.

## Step 15: Configure the Snowflake connection

Paste the following configuration into Notepad:

```ini
[connections.bank360]
accountname = YOUR_ACCOUNT_IDENTIFIER
username = YOUR_USERNAME
role = ROLE_ENGINEER
warehouse = WH_BANK360
database = BANK360
schema = RAW
```

Replace:

- `YOUR_ACCOUNT_IDENTIFIER` with your Snowflake account identifier.
- `YOUR_USERNAME` with your Snowflake username.

Save the file and close Notepad.

**Note:** Each teammate must use their own Snowflake account details. Do not share passwords or commit credentials to GitHub.

## Step 16: Test the SnowSQL connection

**Where:** PowerShell

Run:

```powershell
snowsql -c bank360 -q "select current_user()"
```

**What this command does:**

- `-c bank360` uses the connection named `bank360` from the configuration file.
- `-q` executes the SQL query.
- `select current_user()` displays the currently connected Snowflake username.

Enter your Snowflake password if prompted.

If the connection succeeds and displays your Snowflake username, SnowSQL is configured correctly.

### Important Notes

- SnowSQL must be installed separately on every teammate's computer.
- Each teammate must configure their own Snowflake connection.
- SnowSQL is separate from Python and the `.venv` virtual environment.
- Activating `.venv` does not install or activate SnowSQL.
- Do not upload your SnowSQL configuration file or passwords to GitHub.

---

# PART 4 – BATCH 1 DATA LOADING

## Step 17: Upload Batch 1 CSV files

**Where:** VS Code Terminal / PowerShell

Make sure the terminal is inside `bank360_project` and `.venv` is active.

Run:

```powershell
python scripts/run_pipeline.py --batch 1 --skip-dbt
```

**Purpose:** Runs the Python ingestion pipeline for Batch 1 and uploads the CSV files to the Snowflake stage.

The pipeline uses:

- `scripts/run_pipeline.py`
- `snowflake/05_put_files.sql`
- SnowSQL connection `bank360`
- `data/batch1/`

**Important:** `05_put_files.sql` is invoked by the Python/SnowSQL pipeline. It is not necessary to paste and execute it manually during this pipeline run.

## Step 18: Load staged files into RAW tables

The Python pipeline invokes the stored procedure created in Step 8.

The main loading operation is:

```sql
CALL BANK360.RAW.SP_LOAD_RAW();
```

**Where:** Executed through the SnowSQL/Python pipeline.

**Purpose:** Loads staged CSV data into the corresponding RAW tables.

You do not need to manually execute this command if the Python pipeline has already invoked it.

## Step 19: Verify RAW data loading

**File:**

`06_load_and_verify.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

1. Open the SQL file in VS Code.
2. Copy its complete contents.
3. Paste into a Snowsight worksheet.
4. Execute the statements.

**Purpose:** Verifies the data loaded into Snowflake RAW tables.

---

# PART 5 – DBT CONFIGURATION AND TRANSFORMATION

## Step 20: Create the dbt configuration folder

**Where:** PowerShell

```powershell
New-Item -ItemType Directory -Force "$HOME\.dbt"
```

**Purpose:** Creates the dbt configuration directory in your Windows user folder.

## Step 21: Create the dbt profile configuration file

First, copy the project's example profile:

```powershell
Copy-Item .\dbt_bank360\profiles.yml.example "$HOME\.dbt\profiles.yml" -Force
```

**Purpose:** Creates your actual dbt profile from the example configuration.

If you need to create the file manually instead:

```powershell
New-Item -ItemType File -Force "$HOME\.dbt\profiles.yml"
```

Open it:

```powershell
notepad "$HOME\.dbt\profiles.yml"
```

Use the project's `profiles.yml.example` as the template. Configure the profile name, Snowflake account, user, role, warehouse, database, schema and authentication settings according to that template.

**Important:**

- The profile name must match the profile configured in `dbt_project.yml`.
- Do not guess the profile name or change the example's target settings without checking the project configuration.
- Each teammate must configure their own Snowflake credentials.
- Never commit passwords or other secrets to GitHub.

## Step 22: Set Snowflake environment variables

**Where:** PowerShell

```powershell
$env:SNOWFLAKE_ACCOUNT = "YOUR_ACCOUNT"
$env:SNOWFLAKE_USER = "YOUR_USER"
$env:SNOWFLAKE_PASSWORD = "YOUR_PASSWORD"
```

**Purpose:** Makes the Snowflake credentials available to the current PowerShell session if the project profile uses these environment variables.

Replace the example values with your actual credentials.

These variables are temporary and will need to be set again in a new terminal session if required.

## Step 23: Install dbt dependencies

**Where:** PowerShell, inside `bank360_project`, with `.venv` activated.

```powershell
dbt deps --project-dir .\dbt_bank360
```

**Purpose:** Installs the dbt packages specified in the project, including `dbt_utils`.

## Step 24: Test dbt connection

```powershell
dbt debug --project-dir .\dbt_bank360
```

**Purpose:** Checks the dbt project configuration and Snowflake connection.

Make sure the connection test succeeds before proceeding.

## Step 25: Build dbt models

```powershell
dbt build --project-dir .\dbt_bank360
```

**Purpose:** Builds staging, intermediate and mart models, runs snapshots and executes data quality tests.

Data flow:

```text
RAW
 ↓
STAGING
 ↓
INTERMEDIATE
 ↓
MARTS
```

## Step 26: Generate dbt documentation

Generate the documentation:

```powershell
dbt docs generate --project-dir .\dbt_bank360
```

**Purpose:** Generates documentation for dbt models and their dependencies.

Start the documentation server:

```powershell
dbt docs serve --project-dir .\dbt_bank360
```

**Purpose:** Starts a local website where you can explore dbt documentation and the model lineage graph.

---

# PART 6 – STREAMLIT DASHBOARD

## Step 27: Open dashboard source file

**Where:** VS Code

Open:

`streamlit/streamlit_app.py`

Copy the entire Python code.

## Step 28: Create Streamlit app in Snowflake

**Where:** Snowflake Snowsight

1. Go to **Projects → Streamlit**.
2. Click **+ Streamlit App**.
3. Enter the app name: `BANK360_DASHBOARD`.
4. Select database: `BANK360`.
5. Select schema: `MARTS`.
6. Select warehouse: `WH_BANK360`.
7. Delete the sample code.
8. Paste the complete contents of `streamlit/streamlit_app.py`.
9. Click **Run**.

**Purpose:** Creates and runs the Bank360 analytics dashboard inside Snowflake.

## Step 29: Verify dashboard pages

Check all four pages:

1. Customer 360
2. Transaction Analysis
3. Loan Performance
4. Branch Performance

Verify that the charts, KPIs, tables and filters are displaying correctly.

---

# PART 7 – BATCH 1 BASELINE

## Step 30: Save Batch 1 mart row counts

**Where:** Snowflake Snowsight → Worksheets.

Execute:

```sql
SELECT 'CUSTOMERS' AS TABLE_NAME, COUNT(*) AS ROW_COUNT
FROM BANK360.MARTS.DIM_CUSTOMERS

UNION ALL

SELECT 'ACCOUNTS', COUNT(*)
FROM BANK360.MARTS.DIM_ACCOUNTS

UNION ALL

SELECT 'BRANCHES', COUNT(*)
FROM BANK360.MARTS.DIM_BRANCHES

UNION ALL

SELECT 'LOANS', COUNT(*)
FROM BANK360.MARTS.FCT_LOANS

UNION ALL

SELECT 'TRANSACTIONS', COUNT(*)
FROM BANK360.MARTS.FCT_TRANSACTIONS

ORDER BY TABLE_NAME;
```

**Purpose:** Records the initial Batch 1 mart row counts.

Download the results as CSV and save as:

`Bank360_Batch1_Baseline/batch1_row_counts.csv`

This file serves as the baseline for comparing the data after Batch 2.

---

# PART 8 – BATCH 2 DATA LOADING

## Step 31: Save timestamp before Batch 2

**Where:** Snowflake Snowsight → Worksheets.

Execute:

```sql
SELECT CURRENT_TIMESTAMP();
```

**Purpose:** Saves the point in time before Batch 2 for the later Time Travel demonstration.

Keep the exact timestamp returned by Snowflake. You will need it in Step 36.

## Step 32: Upload and load Batch 2

**Where:** VS Code Terminal / PowerShell.

Make sure `.venv` is active and the terminal is inside `bank360_project`.

```powershell
python scripts/run_pipeline.py --batch 2 --skip-dbt
```

**Purpose:** Uploads and loads the Batch 2 CSV files into Snowflake RAW tables without running dbt.

The pipeline uses the Batch 2 CSV files in `data/batch2/`.

## Step 33: Verify Batch 2 loading

**Where:** Snowflake Snowsight → Worksheets.

Check the Snowflake `COPY_HISTORY` for all five RAW tables:

- Customers
- Accounts
- Branches
- Loans
- Transactions

**Purpose:** Confirms that the Batch 2 files were successfully loaded into Snowflake.

Do not assume that the load failed just because an audit log or stored procedure message reports `NO_NEW_FILES`. Check the actual Snowflake load history and table data.

## Step 34: Rebuild dbt after Batch 2

**Where:** PowerShell, inside `bank360_project`, with `.venv` activated.

```powershell
dbt build --project-dir .\dbt_bank360
```

**Purpose:** Rebuilds the dbt models using the updated RAW data, refreshes the marts, executes snapshots and runs data quality tests.

Check the final dbt results for PASS, WARN, ERROR and SKIP counts.

---

# PART 9 – SNAPSHOTS AND DATA VALIDATION

## Step 35: Verify dbt snapshots

**File:**

`09_verify_snapshots.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

1. Open `09_verify_snapshots.sql` in VS Code.
2. Copy the complete contents.
3. Paste them into a Snowsight worksheet.
4. Execute the SQL statements.

**Purpose:** Verifies the dbt snapshot results and checks the historical records maintained by the project.

Snapshots help track changes to records over time.

---

# PART 10 – TIME TRAVEL AND CLONING

## Step 36: Demonstrate Snowflake Time Travel and cloning

**File:**

`07_time_travel_and_clone.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

1. Open `07_time_travel_and_clone.sql` in VS Code.
2. Copy the complete contents.
3. Paste them into a new Snowsight worksheet.
4. Before executing, locate the sample timestamp in the SQL file.
5. Replace it with the exact timestamp saved in Step 31.
6. Execute the SQL statements.

Use the timestamp in the same format returned by Snowflake.

**Purpose:**

This script demonstrates:

- Querying historical data using Snowflake Time Travel.
- Creating a clone of a table or database object.
- Comparing the original and cloned data.
- Making changes to the clone without changing the original.
- Checking storage usage.
- Dropping the temporary clone after the demonstration.

**Important:** Use the saved pre-Batch-2 timestamp. Do not replace it with the current timestamp.

---

# PART 11 – MONITORING

## Step 37: Execute Snowflake monitoring queries

**File:**

`08_monitoring.sql`

**Where to execute:** Snowflake Snowsight → Worksheets.

1. Open `08_monitoring.sql` in VS Code.
2. Copy the entire SQL file.
3. Paste it into a Snowsight worksheet.
4. Execute the statements.

**Purpose:** Runs monitoring queries for the Bank360 project.

The monitoring script includes checks such as:

- Task history.
- Query history.
- Slowest queries.
- Pipeline audit logs.
- Warehouse credit usage.
- Resource monitor information.

**Important Notes:**

- Some account usage information may take time to appear because Snowflake views can have reporting delays.
- Task history may be empty if no tasks have run.
- An empty result does not automatically mean that the project has failed.
- Some monitoring queries require elevated permissions such as `ACCOUNTADMIN`; follow the role changes included in the SQL script.

---

# PART 12 – REFRESH AND VERIFY DASHBOARD

## Step 38: Refresh the Streamlit dashboard after Batch 2

**Where:** Snowflake Snowsight → Projects → Streamlit.

1. Open the existing `BANK360_DASHBOARD` app.
2. Refresh or rerun the app.
3. Check all four dashboard pages again.

Verify:

1. **Customer 360:** Customer information and account-related metrics.
2. **Transaction Analysis:** Transaction metrics and visualizations.
3. **Loan Performance:** Loan portfolio and loan-related metrics.
4. **Branch Performance:** Branch-level performance and deposit metrics.

**Purpose:** Ensures the dashboard displays the latest transformed data after Batch 2.

Compare the updated dashboard values with the Batch 1 baseline where applicable.

---

# PART 13 – GITHUB VERSION CONTROL

## Step 39: Check Git changes

**Where:** VS Code Terminal / PowerShell, inside the project repository.

```powershell
git status
```

**Purpose:** Displays the files that have been modified, added or deleted.

Review the changes before committing.

Make sure credentials, passwords, `.venv` and other unnecessary generated files are not included.

## Step 40: Stage project changes

```powershell
git add .
```

**Purpose:** Stages the project changes so they can be included in the next commit.

Check the staged changes:

```powershell
git status
```

## Step 41: Commit the changes

```powershell
git commit -m "Complete Bank360 Batch 2 pipeline and dashboard"
```

**Purpose:** Saves the staged changes as a Git commit with a descriptive message.

## Step 42: Push changes to GitHub

```powershell
git push origin feature/bank360-pipeline
```

**Purpose:** Pushes the committed changes from the local `feature/bank360-pipeline` branch to the remote GitHub repository.

If you are working on a different branch, replace `feature/bank360-pipeline` with your current branch name.

Check GitHub to confirm that the latest commit and project files have been pushed successfully.

---

# FINAL PROJECT CHECKLIST

Use this checklist to confirm that the complete Bank360 project workflow has been executed.

- [ ] GitHub repository cloned.
- [ ] Python virtual environment created and activated.
- [ ] Python dependencies installed.
- [ ] Batch 1 and Batch 2 CSV files checked.
- [ ] Snowflake roles, warehouse and database created.
- [ ] Snowflake file formats, stage and RAW tables created.
- [ ] RAW loading stored procedure created.
- [ ] Snowflake tasks configured.
- [ ] SnowSQL installed and configured.
- [ ] SnowSQL connection tested successfully.
- [ ] Batch 1 CSV files uploaded and loaded.
- [ ] RAW data verified.
- [ ] dbt profile configured.
- [ ] dbt dependencies installed.
- [ ] dbt connection tested.
- [ ] dbt models built successfully.
- [ ] dbt documentation generated.
- [ ] Streamlit dashboard created and tested.
- [ ] Batch 1 baseline row counts saved.
- [ ] Pre-Batch-2 timestamp saved.
- [ ] Batch 2 CSV files uploaded and loaded.
- [ ] Batch 2 loading verified.
- [ ] dbt models rebuilt after Batch 2.
- [ ] dbt snapshots verified.
- [ ] Time Travel and cloning demonstrated.
- [ ] Snowflake monitoring queries executed.
- [ ] Dashboard refreshed and verified after Batch 2.
- [ ] Git changes committed and pushed to GitHub.

---

# TECHNOLOGY STACK

| Technology   | Purpose                                            |
| ------------ | -------------------------------------------------- |
| Python       | Data ingestion and pipeline execution              |
| SnowSQL      | Connecting to Snowflake from PowerShell            |
| Snowflake    | Cloud data warehouse and data storage              |
| dbt          | Data transformation, snapshots and testing         |
| Streamlit    | Interactive banking analytics dashboard            |
| SQL          | Database setup, loading, validation and monitoring |
| Git & GitHub | Version control and project collaboration          |

**End of Bank360 Project Documentation.**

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
