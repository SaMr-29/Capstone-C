-- =====================================================================================
-- 02_file_formats_stage_raw_tables.sql      (run as ROLE_ENGINEER)
-- File format, internal stage, RAW tables, AUDIT_LOG and the load configuration table.
-- RAW columns are VARCHAR on purpose ("loaded as-is"): bad values never block a load;
-- typing and cleaning happen in dbt staging.
-- Two RAW column names differ from the CSV header because TYPE / TIMESTAMP are SQL keywords:
--   transactions.type -> txn_type, transactions.timestamp -> txn_timestamp
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE WAREHOUSE WH_BANK360;
USE SCHEMA BANK360.RAW;

CREATE OR REPLACE FILE FORMAT FF_BANK360_CSV
  TYPE = CSV
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  NULL_IF = ('')                 -- empty fields (e.g. missing city) load as NULL
  EMPTY_FIELD_AS_NULL = TRUE
  TRIM_SPACE = FALSE             -- keep leading/trailing spaces as-is; staging cleans them
  ERROR_ON_COLUMN_COUNT_MISMATCH = TRUE;

CREATE STAGE IF NOT EXISTS STG_BANK360
  FILE_FORMAT = FF_BANK360_CSV
  DIRECTORY = (ENABLE = TRUE)
  COMMENT = 'Internal stage. Layout: @STG_BANK360/batch1/*.csv, @STG_BANK360/batch2/*.csv';

-- ---- RAW tables --------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS RAW.CUSTOMERS (
  customer_id VARCHAR, name VARCHAR, date_of_birth VARCHAR, city VARCHAR, segment VARCHAR, registration_date VARCHAR,
  _source_file VARCHAR, _file_row_number NUMBER, _loaded_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP());

CREATE TABLE IF NOT EXISTS RAW.ACCOUNTS (
  account_id VARCHAR, customer_id VARCHAR, branch_id VARCHAR, account_type VARCHAR, balance VARCHAR, open_date VARCHAR, status VARCHAR,
  _source_file VARCHAR, _file_row_number NUMBER, _loaded_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP());

CREATE TABLE IF NOT EXISTS RAW.TRANSACTIONS (
  transaction_id VARCHAR, account_id VARCHAR, txn_type VARCHAR, amount VARCHAR, txn_timestamp VARCHAR, channel VARCHAR,
  _source_file VARCHAR, _file_row_number NUMBER, _loaded_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP());

CREATE TABLE IF NOT EXISTS RAW.LOANS (
  loan_id VARCHAR, customer_id VARCHAR, branch_id VARCHAR, loan_type VARCHAR, principal VARCHAR, tenure_months VARCHAR,
  interest_rate VARCHAR, amount_repaid VARCHAR, days_overdue VARCHAR, status VARCHAR, disbursement_date VARCHAR,
  _source_file VARCHAR, _file_row_number NUMBER, _loaded_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP());

CREATE TABLE IF NOT EXISTS RAW.BRANCHES (
  branch_id VARCHAR, name VARCHAR, city VARCHAR, manager VARCHAR, opening_date VARCHAR,
  _source_file VARCHAR, _file_row_number NUMBER, _loaded_at TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP());

-- ---- Audit table (one row per table + file per load run) ---------------------------
CREATE TABLE IF NOT EXISTS RAW.AUDIT_LOG (
  run_id        VARCHAR,
  table_name    VARCHAR,
  file_name     VARCHAR,
  rows_loaded   NUMBER,
  rows_rejected NUMBER,
  status        VARCHAR,           -- LOADED | PARTIALLY_LOADED | LOAD_FAILED | NO_NEW_FILES | FAILED
  error_message VARCHAR,
  load_time     TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP());

-- ---- Load configuration: what SP_LOAD_RAW loads, in which order --------------------
CREATE OR REPLACE TABLE RAW.LOAD_CONFIG (
  load_order NUMBER, table_name VARCHAR, file_pattern VARCHAR, column_list VARCHAR, select_list VARCHAR);

INSERT INTO RAW.LOAD_CONFIG VALUES
 (1, 'BRANCHES',     '.*branches_batch[0-9]+[.]csv',
     'branch_id, name, city, manager, opening_date', '$1,$2,$3,$4,$5'),
 (2, 'CUSTOMERS',    '.*customers_batch[0-9]+[.]csv',
     'customer_id, name, date_of_birth, city, segment, registration_date', '$1,$2,$3,$4,$5,$6'),
 (3, 'ACCOUNTS',     '.*accounts_batch[0-9]+[.]csv',
     'account_id, customer_id, branch_id, account_type, balance, open_date, status', '$1,$2,$3,$4,$5,$6,$7'),
 (4, 'TRANSACTIONS', '.*transactions_batch[0-9]+[.]csv',
     'transaction_id, account_id, txn_type, amount, txn_timestamp, channel', '$1,$2,$3,$4,$5,$6'),
 (5, 'LOANS',        '.*loans_batch[0-9]+[.]csv',
     'loan_id, customer_id, branch_id, loan_type, principal, tenure_months, interest_rate, amount_repaid, days_overdue, status, disbursement_date',
     '$1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11');

SHOW TABLES IN SCHEMA BANK360.RAW;
