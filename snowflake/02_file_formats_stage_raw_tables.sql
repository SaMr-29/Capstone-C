-- =============================================================================
-- Bank360 Data Engineering Project
-- Script 02: File Formats, Internal Stage, and RAW Tables
-- =============================================================================

USE ROLE ROLE_BANK360_ENG;
USE WAREHOUSE WH_BANK360_XS;
USE DATABASE BANK360;
USE SCHEMA RAW;

-- 1. CSV File Format
CREATE OR REPLACE FILE FORMAT FF_BANK360_CSV
    TYPE = CSV
    SKIP_HEADER = 1
    FIELD_DELIMITER = ','
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    TRIM_SPACE = FALSE
    NULL_IF = ('', 'NULL', 'null')
    EMPTY_FIELD_AS_NULL = TRUE
    DATE_FORMAT = 'YYYY-MM-DD'
    TIMESTAMP_FORMAT = 'YYYY-MM-DD HH24:MI:SS'
    COMMENT = 'Standard CSV format for Bank360 batch files';

-- 2. Internal Named Stage
CREATE OR REPLACE STAGE STG_BANK360_RAW
    FILE_FORMAT = FF_BANK360_CSV
    DIRECTORY = (ENABLE = TRUE)
    COMMENT = 'Internal stage holding batch1/ and batch2/ CSV files';

-- 3. RAW Tables (original CSV columns loaded as-is + ingestion metadata)
CREATE OR REPLACE TABLE RAW_CUSTOMERS (
    customer_id        VARCHAR(32),
    name               VARCHAR(200),
    date_of_birth      DATE,
    city               VARCHAR(100),
    segment            VARCHAR(50),
    registration_date  DATE,
    source_file        VARCHAR(500),
    file_row_number    NUMBER,
    loaded_at          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE TABLE RAW_BRANCHES (
    branch_id          VARCHAR(32),
    name               VARCHAR(200),
    city               VARCHAR(100),
    manager            VARCHAR(200),
    opening_date       DATE,
    source_file        VARCHAR(500),
    file_row_number    NUMBER,
    loaded_at          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE TABLE RAW_ACCOUNTS (
    account_id         VARCHAR(32),
    customer_id        VARCHAR(32),
    branch_id          VARCHAR(32),
    account_type       VARCHAR(50),
    balance            NUMBER(18, 2),
    open_date          DATE,
    status             VARCHAR(50),
    source_file        VARCHAR(500),
    file_row_number    NUMBER,
    loaded_at          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE TABLE RAW_TRANSACTIONS (
    transaction_id     VARCHAR(32),
    account_id         VARCHAR(32),
    type               VARCHAR(50),
    amount             NUMBER(18, 2),
    timestamp          TIMESTAMP_NTZ,
    channel            VARCHAR(50),
    source_file        VARCHAR(500),
    file_row_number    NUMBER,
    loaded_at          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE OR REPLACE TABLE RAW_LOANS (
    loan_id            VARCHAR(32),
    customer_id        VARCHAR(32),
    branch_id          VARCHAR(32),
    loan_type          VARCHAR(50),
    principal          NUMBER(18, 2),
    tenure_months      NUMBER(10, 0),
    interest_rate      NUMBER(6, 2),
    amount_repaid      NUMBER(18, 2),
    days_overdue       NUMBER(10, 0),
    status             VARCHAR(50),
    disbursement_date  DATE,
    source_file        VARCHAR(500),
    file_row_number    NUMBER,
    loaded_at          TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

SHOW FILE FORMATS IN SCHEMA BANK360.RAW;
SHOW STAGES IN SCHEMA BANK360.RAW;
SHOW TABLES IN SCHEMA BANK360.RAW;
