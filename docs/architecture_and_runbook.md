# Bank360 Execution Runbook (Step-by-Step Guide)

This runbook walks through every step needed to execute the Bank360 pipeline on your Snowflake trial account, build the dbt project, simulate the Batch 2 refresh, launch the Streamlit in Snowflake app, and collect evidence for submission.

---

## Step 1: Verify & Profile Synthetic Data (Local)
Datasets for Batch 1 and Batch 2 are already generated in `bank360_dataset/bank360_dataset/data/`. To regenerate or re-profile from scratch:
```bash
cd bank360_dataset/bank360_dataset
pip install pandas numpy
python generate_bank360.py --batch 1
python generate_bank360.py --batch 2
python profile_bank360.py --batch 1
python profile_bank360.py --batch 2
```

---

## Step 2: Set Up Snowflake Objects (Snowsight + SnowSQL)
1. Open **Snowsight** -> **Projects** -> **Workspaces** (or a SQL Worksheet).
2. Run [`snowflake/01_setup_roles_wh_db.sql`](../snowflake/01_setup_roles_wh_db.sql) as `ACCOUNTADMIN`:
   - Creates `ROLE_BANK360_ENG`, `ROLE_BANK360_ANALYST`
   - Creates `WH_BANK360_XS` (`XSMALL`, `AUTO_SUSPEND = 60`)
   - Creates database `BANK360` and schemas `RAW`, `STAGING`, `INTERMEDIATE`, `MARTS`, `SNAPSHOTS`
3. Run [`snowflake/02_file_formats_stage_raw_tables.sql`](../snowflake/02_file_formats_stage_raw_tables.sql):
   - Creates `FF_BANK360_CSV`, internal stage `STG_BANK360_RAW`, and the 5 `RAW_*` tables.
4. Upload **Batch 1** CSV files to `@BANK360.RAW.STG_BANK360_RAW/batch1/`:
   - **Option A (SnowSQL CLI)**:
     ```bash
     snowsql -a <account_identifier> -u CDROCKS1117
     USE ROLE ROLE_BANK360_ENG;
     USE WAREHOUSE WH_BANK360_XS;
     PUT file://C:/Users/ChetanNaik/Downloads/Capstone-C-main/Capstone-C-main/bank360_dataset/bank360_dataset/data/batch1/*.csv @BANK360.RAW.STG_BANK360_RAW/batch1/ AUTO_COMPRESS=TRUE;
     ```
   - **Option B (Snowsight UI)**: Go to **Data -> Databases -> BANK360 -> RAW -> Stages -> STG_BANK360_RAW -> + Files**, create/enter folder `batch1`, and upload the 5 CSVs from `data/batch1/`.
5. Run [`snowflake/03_load_batch1_copy_into.sql`](../snowflake/03_load_batch1_copy_into.sql) to load Batch 1 into `RAW` via `COPY INTO`.
6. Run [`snowflake/04_stored_proc_and_audit.sql`](../snowflake/04_stored_proc_and_audit.sql) to create `AUDIT_LOG` and `SP_LOAD_RAW_FROM_STAGE`.
7. Run [`snowflake/05_time_travel_and_clone.sql`](../snowflake/05_time_travel_and_clone.sql) to verify Time Travel (`BEFORE(STATEMENT => ...)`) and Zero-Copy Cloning (`CLONE`).

---

## Step 3: Run dbt Transformations, Tests & Docs (Local CLI)
1. Install `dbt-snowflake`:
   ```bash
   pip install dbt-snowflake
   ```
2. Configure `~/.dbt/profiles.yml` (Windows: `%USERPROFILE%\.dbt\profiles.yml`) using `dbt_bank360/profiles.yml.example` as a template, and set your password environment variable:
   ```powershell
   $env:SNOWFLAKE_PASSWORD = "<your-snowflake-password>"
   ```
3. Run dbt packages and build (models + tests + snapshots):
   ```bash
   cd dbt_bank360
   dbt debug
   dbt deps
   dbt build
   ```
4. Generate and serve dbt documentation:
   ```bash
   dbt docs generate
   dbt docs serve
   ```

---

## Step 4: Deploy Streamlit in Snowflake Dashboard
1. In Snowsight, navigate to **Projects -> Streamlit -> + Streamlit App**.
2. Name: `BANK360_ANALYTICS`, Database: `BANK360`, Schema: `MARTS`, Warehouse: `WH_BANK360_XS`.
3. Paste the contents of [`streamlit_app/streamlit_app.py`](../streamlit_app/streamlit_app.py) into the editor and click **Run**.
4. Verify all 4 pages (**Customer 360**, **Transaction Analysis**, **Loan Performance**, **Branch Performance**) and all sidebar filters (Date Range, Branch, Customer Segment, Transaction Type).

---

## Step 5: Automation & Batch 2 Refresh Simulation
1. Run [`snowflake/06_tasks_and_monitoring.sql`](../snowflake/06_tasks_and_monitoring.sql) (Part 1) to create `TSK_DAILY_RAW_LOAD`.
2. Upload **Batch 2** CSVs from `data/batch2/` into `@BANK360.RAW.STG_BANK360_RAW/batch2/` (via SnowSQL `PUT` or Snowsight Stage Upload).
3. Trigger the load either via the Task or Stored Procedure:
   ```sql
   EXECUTE TASK BANK360.RAW.TSK_DAILY_RAW_LOAD;
   -- or directly:
   CALL BANK360.RAW.SP_LOAD_RAW_FROM_STAGE('batch2');
   ```
4. Inspect `BANK360.RAW.AUDIT_LOG` to confirm Batch 2 rows loaded with zero rejections.
5. Re-run dbt from the command line:
   ```bash
   cd dbt_bank360
   dbt build
   ```
6. Run the Snapshot Verification and Pipeline Monitoring queries in [`snowflake/06_tasks_and_monitoring.sql`](../snowflake/06_tasks_and_monitoring.sql) (Parts 2 & 3) to verify:
   - `SNAP_CUSTOMERS` captured the 100 customer segment/city changes (`dbt_valid_to IS NOT NULL` on old versions)
   - `SNAP_ACCOUNTS` captured the 122 account status/type changes
   - `TASK_HISTORY`, `QUERY_HISTORY_BY_WAREHOUSE`, and `WAREHOUSE_METERING_HISTORY` credit consumption
7. Suspend `TSK_DAILY_RAW_LOAD` (`ALTER TASK BANK360.RAW.TSK_DAILY_RAW_LOAD SUSPEND;`) once testing is complete to preserve trial credits.
