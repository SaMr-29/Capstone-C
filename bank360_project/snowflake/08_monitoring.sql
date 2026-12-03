-- =====================================================================================
-- 08_monitoring.sql      (run as ROLE_ENGINEER unless noted)
-- Check task history, query history and warehouse credits used.
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE WAREHOUSE WH_BANK360;

-- ---- Task history (last 7 days) ------------------------------------------------------
SELECT name, state, scheduled_time, completed_time, error_code, error_message
FROM TABLE(BANK360.INFORMATION_SCHEMA.TASK_HISTORY(
       SCHEDULED_TIME_RANGE_START => DATEADD('day', -7, CURRENT_TIMESTAMP()),
       RESULT_LIMIT => 100))
ORDER BY scheduled_time DESC;

-- ---- Query history for this warehouse: the load and dbt work -------------------------
SELECT query_id, query_type, user_name, warehouse_name, execution_status,
       ROUND(total_elapsed_time / 1000, 1) AS seconds, rows_produced, LEFT(query_text, 120) AS query_text
FROM TABLE(BANK360.INFORMATION_SCHEMA.QUERY_HISTORY(
       END_TIME_RANGE_START => DATEADD('hour', -24, CURRENT_TIMESTAMP()), RESULT_LIMIT => 1000))
WHERE warehouse_name = 'WH_BANK360'
ORDER BY start_time DESC
LIMIT 100;

-- Slowest statements
SELECT query_id, ROUND(total_elapsed_time / 1000, 1) AS seconds, LEFT(query_text, 120) AS query_text
FROM TABLE(BANK360.INFORMATION_SCHEMA.QUERY_HISTORY(
       END_TIME_RANGE_START => DATEADD('hour', -24, CURRENT_TIMESTAMP()), RESULT_LIMIT => 1000))
WHERE warehouse_name = 'WH_BANK360'
ORDER BY total_elapsed_time DESC LIMIT 10;

-- ---- Load audit ----------------------------------------------------------------------
SELECT run_id, MIN(load_time) AS started, COUNT(*) AS file_rows, SUM(rows_loaded) AS rows_loaded,
       SUM(rows_rejected) AS rows_rejected, COUNT_IF(status = 'FAILED') AS failed
FROM BANK360.RAW.AUDIT_LOG GROUP BY run_id ORDER BY started DESC;

-- ---- Warehouse credits used (needs ACCOUNTADMIN; ACCOUNT_USAGE lags up to ~3 hours) ----
USE ROLE ACCOUNTADMIN;
SELECT warehouse_name, DATE_TRUNC('day', start_time) AS day,
       ROUND(SUM(credits_used), 4) AS credits_used,
       ROUND(SUM(credits_used_compute), 4) AS compute_credits
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE warehouse_name = 'WH_BANK360' AND start_time >= DATEADD('day', -14, CURRENT_TIMESTAMP())
GROUP BY 1, 2 ORDER BY 2 DESC;

-- Resource monitor usage vs quota
SHOW RESOURCE MONITORS LIKE 'RM_BANK360';
USE ROLE ROLE_ENGINEER;
