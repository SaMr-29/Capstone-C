-- =====================================================================================
-- 07_time_travel_and_clone.sql      (run as ROLE_ENGINEER)
-- Time Travel query + zero-copy clone on RAW.CUSTOMERS, and how each is used in this project.
-- Trial accounts are Enterprise edition: Time Travel retention can be 0-90 days (default 1 day).
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE WAREHOUSE WH_BANK360;
USE SCHEMA BANK360.RAW;

ALTER TABLE RAW.CUSTOMERS SET DATA_RETENTION_TIME_IN_DAYS = 7;

-- ---- Time Travel ---------------------------------------------------------------------
-- Run this BEFORE loading batch 2 and note the timestamp (or use the query id of the load):
SELECT CURRENT_TIMESTAMP() AS before_batch2;

-- After batch 2 is loaded, compare "now" with "before batch 2" (replace the timestamp):
SELECT COUNT(*) AS rows_now FROM RAW.CUSTOMERS;
SELECT COUNT(*) AS rows_before_batch2
FROM RAW.CUSTOMERS AT (TIMESTAMP => '2026-01-01 10:00:00 +0530'::TIMESTAMP_LTZ);   -- <-- put your timestamp here
-- Alternatives:  AT (OFFSET => -60*30)   (30 minutes ago)    |   BEFORE (STATEMENT => '<query_id>')

-- Recover from a bad load: rebuild the table as it was before the bad statement
-- CREATE OR REPLACE TABLE RAW.CUSTOMERS CLONE RAW.CUSTOMERS AT (TIMESTAMP => '<ts before bad load>'::TIMESTAMP_LTZ);

-- ---- Zero-copy clone -----------------------------------------------------------------
CREATE OR REPLACE TABLE RAW.CUSTOMERS_CLONE CLONE RAW.CUSTOMERS;      -- instant, no extra storage at creation

SELECT COUNT(*) AS original_rows FROM RAW.CUSTOMERS;
SELECT COUNT(*) AS clone_rows    FROM RAW.CUSTOMERS_CLONE;

-- The clone is independent: change it and the original stays untouched
UPDATE RAW.CUSTOMERS_CLONE SET segment = 'TEST' WHERE customer_id = 'CUST000001';
SELECT 'original' src, segment FROM RAW.CUSTOMERS       WHERE customer_id = 'CUST000001' LIMIT 1
UNION ALL
SELECT 'clone',        segment FROM RAW.CUSTOMERS_CLONE WHERE customer_id = 'CUST000001' LIMIT 1;

-- Only changed micro-partitions use extra storage:
SELECT table_name, active_bytes, clone_group_id FROM BANK360.INFORMATION_SCHEMA.TABLE_STORAGE_METRICS
WHERE table_schema = 'RAW' AND table_name IN ('CUSTOMERS', 'CUSTOMERS_CLONE');

DROP TABLE IF EXISTS RAW.CUSTOMERS_CLONE;

-- ---- How these are used in this project ---------------------------------------------
-- Time Travel: (1) undo a bad or partial load into RAW without re-uploading files; (2) prove what the data looked
--   like before batch 2 when you explain the snapshot results; (3) debug a failing dbt test by querying the table
--   as it was before the last run. Longer retention costs storage, so keep 7 days on RAW only.
-- Zero-copy clone: (1) CREATE DATABASE BANK360_DEV CLONE BANK360 gives a full dev/test copy for trying dbt model
--   changes without touching production marts and without duplicating storage; (2) clone RAW.* before replaying a
--   batch so the original is a safe fallback; (3) clone MARTS before a risky model change to compare old vs new output.
