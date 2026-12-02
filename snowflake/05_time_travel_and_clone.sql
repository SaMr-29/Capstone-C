-- =============================================================================
-- Bank360 Data Engineering Project
-- Script 05: Time Travel Query & Zero-Copy Clone Demonstration
-- =============================================================================

USE ROLE ROLE_BANK360_ENG;
USE WAREHOUSE WH_BANK360_XS;
USE DATABASE BANK360;
USE SCHEMA RAW;

-- -----------------------------------------------------------------------------
-- 1. Zero-Copy Clone
-- Create an instant zero-copy backup/sandbox clone of RAW_ACCOUNTS before
-- applying Batch 2 updates or testing transformations.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE BANK360.RAW.RAW_ACCOUNTS_CLONE
    CLONE BANK360.RAW.RAW_ACCOUNTS;

SELECT COUNT(*) AS cloned_row_count FROM BANK360.RAW.RAW_ACCOUNTS_CLONE;

-- -----------------------------------------------------------------------------
-- 2. Time Travel Query
-- Example: simulate an accidental update on RAW_ACCOUNTS_CLONE, then recover
-- the pre-update state using Time Travel BEFORE(STATEMENT => ...).
-- -----------------------------------------------------------------------------
UPDATE BANK360.RAW.RAW_ACCOUNTS_CLONE
SET balance = 0
WHERE status = 'Active';

-- Capture the query ID of the accidental UPDATE
SET bad_update_qid = LAST_QUERY_ID();

-- Compare corrupted state vs Time Travel state right before the UPDATE
SELECT 'CURRENT_CORRUPTED' AS state, COUNT(*) AS zero_balance_active_accounts
FROM BANK360.RAW.RAW_ACCOUNTS_CLONE
WHERE status = 'Active' AND balance = 0
UNION ALL
SELECT 'TIME_TRAVEL_BEFORE' AS state, COUNT(*) AS zero_balance_active_accounts
FROM BANK360.RAW.RAW_ACCOUNTS_CLONE BEFORE(STATEMENT => $bad_update_qid)
WHERE status = 'Active' AND balance = 0;

-- Also works by time offset (e.g., 5 minutes ago):
-- SELECT COUNT(*) FROM BANK360.RAW.RAW_ACCOUNTS AT(OFFSET => -60*5);

-- Restore table cleanly via Time Travel clone + SWAP (Snowflake does not allow
-- cloning a table directly onto its own name with CREATE OR REPLACE):
CREATE OR REPLACE TABLE BANK360.RAW.RAW_ACCOUNTS_RESTORED
    CLONE BANK360.RAW.RAW_ACCOUNTS_CLONE BEFORE(STATEMENT => $bad_update_qid);

ALTER TABLE BANK360.RAW.RAW_ACCOUNTS_CLONE
    SWAP WITH BANK360.RAW.RAW_ACCOUNTS_RESTORED;

DROP TABLE IF EXISTS BANK360.RAW.RAW_ACCOUNTS_RESTORED;

-- Verify restoration: active zero-balance count is back to pre-update state
SELECT COUNT(*) AS zero_balance_active_after_restore
FROM BANK360.RAW.RAW_ACCOUNTS_CLONE
WHERE status = 'Active' AND balance = 0;

-- How Time Travel & Zero-Copy Cloning are used in Bank360:
-- 1. Zero-Copy Clone: Instantly create isolated dev/QA copies of BANK360 (or
--    MARTS/RAW tables) for testing dbt schema changes or Batch 2 refresh runs
--    without duplicating storage costs.
-- 2. Time Travel: Audit pre-batch states, compare Batch 1 vs Batch 2 deltas,
--    and recover immediately from accidental DML/TRUNCATE or bad COPY INTO loads.
