-- =============================================================================
-- Bank360 Data Engineering Project
-- Script 03: Stage Upload (SnowSQL PUT) and Initial Batch 1 COPY INTO Load
-- =============================================================================

USE ROLE ROLE_BANK360_ENG;
USE WAREHOUSE WH_BANK360_XS;
USE DATABASE BANK360;
USE SCHEMA RAW;

-- -----------------------------------------------------------------------------
-- STEP A: Upload Batch 1 CSV files to internal stage
-- Note: PUT must be run from SnowSQL CLI (or Snowsight -> Data -> Stage Upload)
-- Update the local path if your repository is located elsewhere.
-- -----------------------------------------------------------------------------
-- SnowSQL commands:
--   PUT file://C:/Users/ChetanNaik/Downloads/Capstone-C-main/Capstone-C-main/bank360_dataset/bank360_dataset/data/batch1/*.csv @BANK360.RAW.STG_BANK360_RAW/batch1/ AUTO_COMPRESS=TRUE OVERWRITE=FALSE;
--   ALTER STAGE BANK360.RAW.STG_BANK360_RAW REFRESH;
--   LIST @BANK360.RAW.STG_BANK360_RAW/batch1/;

-- -----------------------------------------------------------------------------
-- STEP B: Direct COPY INTO commands for initial Batch 1 load
-- -----------------------------------------------------------------------------

COPY INTO BANK360.RAW.RAW_CUSTOMERS (
    customer_id, name, date_of_birth, city, segment, registration_date,
    source_file, file_row_number, loaded_at
)
FROM (
    SELECT $1, $2, TO_DATE($3, 'YYYY-MM-DD'), $4, $5, TO_DATE($6, 'YYYY-MM-DD'),
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @BANK360.RAW.STG_BANK360_RAW/batch1/
)
PATTERN = '.*customers_batch1[.]csv.*'
FILE_FORMAT = (FORMAT_NAME = 'BANK360.RAW.FF_BANK360_CSV')
ON_ERROR = 'CONTINUE';

COPY INTO BANK360.RAW.RAW_BRANCHES (
    branch_id, name, city, manager, opening_date,
    source_file, file_row_number, loaded_at
)
FROM (
    SELECT $1, $2, $3, $4, TO_DATE($5, 'YYYY-MM-DD'),
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @BANK360.RAW.STG_BANK360_RAW/batch1/
)
PATTERN = '.*branches_batch1[.]csv.*'
FILE_FORMAT = (FORMAT_NAME = 'BANK360.RAW.FF_BANK360_CSV')
ON_ERROR = 'CONTINUE';

COPY INTO BANK360.RAW.RAW_ACCOUNTS (
    account_id, customer_id, branch_id, account_type, balance, open_date, status,
    source_file, file_row_number, loaded_at
)
FROM (
    SELECT $1, $2, $3, $4, TO_DECIMAL($5, 18, 2), TO_DATE($6, 'YYYY-MM-DD'), $7,
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @BANK360.RAW.STG_BANK360_RAW/batch1/
)
PATTERN = '.*accounts_batch1[.]csv.*'
FILE_FORMAT = (FORMAT_NAME = 'BANK360.RAW.FF_BANK360_CSV')
ON_ERROR = 'CONTINUE';

COPY INTO BANK360.RAW.RAW_TRANSACTIONS (
    transaction_id, account_id, type, amount, timestamp, channel,
    source_file, file_row_number, loaded_at
)
FROM (
    SELECT $1, $2, $3, TO_DECIMAL($4, 18, 2), TO_TIMESTAMP_NTZ($5, 'YYYY-MM-DD HH24:MI:SS'), $6,
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @BANK360.RAW.STG_BANK360_RAW/batch1/
)
PATTERN = '.*transactions_batch1[.]csv.*'
FILE_FORMAT = (FORMAT_NAME = 'BANK360.RAW.FF_BANK360_CSV')
ON_ERROR = 'CONTINUE';

COPY INTO BANK360.RAW.RAW_LOANS (
    loan_id, customer_id, branch_id, loan_type, principal, tenure_months,
    interest_rate, amount_repaid, days_overdue, status, disbursement_date,
    source_file, file_row_number, loaded_at
)
FROM (
    SELECT $1, $2, $3, $4, TO_DECIMAL($5, 18, 2), TO_NUMBER($6),
           TO_DECIMAL($7, 6, 2), TO_DECIMAL($8, 18, 2), TO_NUMBER($9), $10,
           TO_DATE($11, 'YYYY-MM-DD'),
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @BANK360.RAW.STG_BANK360_RAW/batch1/
)
PATTERN = '.*loans_batch1[.]csv.*'
FILE_FORMAT = (FORMAT_NAME = 'BANK360.RAW.FF_BANK360_CSV')
ON_ERROR = 'CONTINUE';

-- Verify loaded row counts
SELECT 'RAW_CUSTOMERS'    AS table_name, COUNT(*) AS row_count FROM BANK360.RAW.RAW_CUSTOMERS
UNION ALL
SELECT 'RAW_BRANCHES'     AS table_name, COUNT(*) AS row_count FROM BANK360.RAW.RAW_BRANCHES
UNION ALL
SELECT 'RAW_ACCOUNTS'     AS table_name, COUNT(*) AS row_count FROM BANK360.RAW.RAW_ACCOUNTS
UNION ALL
SELECT 'RAW_TRANSACTIONS' AS table_name, COUNT(*) AS row_count FROM BANK360.RAW.RAW_TRANSACTIONS
UNION ALL
SELECT 'RAW_LOANS'        AS table_name, COUNT(*) AS row_count FROM BANK360.RAW.RAW_LOANS;
