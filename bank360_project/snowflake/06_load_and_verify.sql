-- =====================================================================================
-- 06_load_and_verify.sql      (run as ROLE_ENGINEER in Snowsight, after 05_put_files.sql)
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE WAREHOUSE WH_BANK360;

CALL BANK360.RAW.SP_LOAD_RAW();

-- What happened in the latest run(s)
SELECT * FROM BANK360.RAW.AUDIT_LOG ORDER BY load_time DESC, table_name LIMIT 50;

-- Row counts (include the duplicate rows injected on purpose; staging removes them)
SELECT 'CUSTOMERS' t, COUNT(*) n FROM BANK360.RAW.CUSTOMERS UNION ALL
SELECT 'ACCOUNTS',    COUNT(*)   FROM BANK360.RAW.ACCOUNTS  UNION ALL
SELECT 'TRANSACTIONS',COUNT(*)   FROM BANK360.RAW.TRANSACTIONS UNION ALL
SELECT 'LOANS',       COUNT(*)   FROM BANK360.RAW.LOANS     UNION ALL
SELECT 'BRANCHES',    COUNT(*)   FROM BANK360.RAW.BRANCHES;
-- Expected after batch 1: 5025 / 8169 / 262895 / 1045 / 25
-- Expected after batch 2: 5251 / 8562 / 287125 / 2014 / 28

-- Rejected rows must be 0 for this dataset
SELECT table_name, SUM(rows_loaded) loaded, SUM(rows_rejected) rejected
FROM BANK360.RAW.AUDIT_LOG WHERE status <> 'NO_NEW_FILES' GROUP BY 1 ORDER BY 1;

-- Re-running the procedure must load nothing new (idempotent): expect NO_NEW_FILES rows
CALL BANK360.RAW.SP_LOAD_RAW();
SELECT table_name, file_name, status FROM BANK360.RAW.AUDIT_LOG ORDER BY load_time DESC LIMIT 5;

-- ---- Role check: analysts can read MARTS (after dbt build) but cannot write or see RAW ----
-- USE ROLE ROLE_ANALYST;
-- SELECT COUNT(*) FROM BANK360.MARTS.DIM_CUSTOMERS;            -- works
-- SELECT COUNT(*) FROM BANK360.RAW.CUSTOMERS;                  -- fails: no privilege
-- DELETE FROM BANK360.MARTS.DIM_CUSTOMERS;                     -- fails: read-only
