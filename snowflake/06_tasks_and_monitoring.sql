-- =============================================================================
-- Bank360 Data Engineering Project
-- Script 06: Scheduled Tasks, Batch 2 Simulation, and Pipeline Monitoring
-- =============================================================================

USE ROLE ROLE_BANK360_ENG;
USE WAREHOUSE WH_BANK360_XS;
USE DATABASE BANK360;
USE SCHEMA RAW;

-- 1. Daily Scheduled Task calling SP_LOAD_RAW_FROM_STAGE
-- Runs daily at 02:00 AM IST (Asia/Kolkata) to ingest newly arrived files.
CREATE OR REPLACE TASK BANK360.RAW.TSK_DAILY_RAW_LOAD
    WAREHOUSE = WH_BANK360_XS
    SCHEDULE = 'USING CRON 0 2 * * * Asia/Kolkata'
    COMMENT = 'Daily task to load newly arrived Bank360 CSV files from stage into RAW'
AS
    CALL BANK360.RAW.SP_LOAD_RAW_FROM_STAGE('batch2');

-- Tasks are created in SUSPENDED state by default.
-- To enable automated schedule:
-- ALTER TASK BANK360.RAW.TSK_DAILY_RAW_LOAD RESUME;
--
-- To trigger immediately for testing / Batch 2 refresh simulation:
-- EXECUTE TASK BANK360.RAW.TSK_DAILY_RAW_LOAD;
--
-- Remember to suspend when done testing on a trial account if not needed:
-- ALTER TASK BANK360.RAW.TSK_DAILY_RAW_LOAD SUSPEND;

-- -----------------------------------------------------------------------------
-- 2. Snapshot Verification Queries (run after Batch 2 load + `dbt build`)
-- -----------------------------------------------------------------------------
-- Check SCD Type 2 history captured in snap_customers (segment & city changes)
SELECT customer_id, customer_name, city, segment, dbt_valid_from, dbt_valid_to
FROM BANK360.SNAPSHOTS.SNAP_CUSTOMERS
WHERE customer_id IN (
    SELECT customer_id
    FROM BANK360.SNAPSHOTS.SNAP_CUSTOMERS
    GROUP BY customer_id
    HAVING COUNT(*) > 1
)
ORDER BY customer_id, dbt_valid_from;

-- Check SCD Type 2 history captured in snap_accounts (account_type & status changes)
SELECT account_id, customer_id, account_type, status, dbt_valid_from, dbt_valid_to
FROM BANK360.SNAPSHOTS.SNAP_ACCOUNTS
WHERE account_id IN (
    SELECT account_id
    FROM BANK360.SNAPSHOTS.SNAP_ACCOUNTS
    GROUP BY account_id
    HAVING COUNT(*) > 1
)
ORDER BY account_id, dbt_valid_from;

-- -----------------------------------------------------------------------------
-- 3. Pipeline Monitoring: Audit Log, Task History, Query History, Credits Used
-- -----------------------------------------------------------------------------
-- Audit log runs
SELECT audit_id, batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, load_time
FROM BANK360.RAW.AUDIT_LOG
ORDER BY load_time DESC;

-- Task execution history (last 7 days)
SELECT name, state, scheduled_time, completed_time, error_code, error_message
FROM TABLE(BANK360.INFORMATION_SCHEMA.TASK_HISTORY(
    SCHEDULED_TIME_RANGE_START => DATEADD('day', -7, CURRENT_TIMESTAMP()),
    TASK_NAME => 'TSK_DAILY_RAW_LOAD'
))
ORDER BY scheduled_time DESC;

-- Recent query history for Bank360 warehouse
SELECT query_id, user_name, role_name, warehouse_name, execution_status,
       total_elapsed_time / 1000.0 AS elapsed_sec, rows_produced, start_time, LEFT(query_text, 120) AS query_snippet
FROM TABLE(BANK360.INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE(
    WAREHOUSE_NAME => 'WH_BANK360_XS',
    RESULT_LIMIT => 50
))
ORDER BY start_time DESC;

-- Warehouse credit consumption (Account Usage has up to ~45 min latency)
SELECT warehouse_name,
       SUM(credits_used) AS total_credits_used,
       SUM(credits_used_compute) AS compute_credits,
       SUM(credits_used_cloud_services) AS cloud_services_credits,
       MIN(start_time) AS window_start,
       MAX(end_time) AS window_end
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE warehouse_name = 'WH_BANK360_XS'
  AND start_time >= DATEADD('day', -30, CURRENT_TIMESTAMP())
GROUP BY warehouse_name;


