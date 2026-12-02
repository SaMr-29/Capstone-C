-- =============================================================================
-- Bank360 Data Engineering Project
-- Script 04: Audit Log Table and Snowflake Scripting Load Stored Procedure
-- =============================================================================

USE ROLE ROLE_BANK360_ENG;
USE WAREHOUSE WH_BANK360_XS;
USE DATABASE BANK360;
USE SCHEMA RAW;

-- 1. Audit Log Table
CREATE OR REPLACE TABLE BANK360.RAW.AUDIT_LOG (
    audit_id        NUMBER AUTOINCREMENT PRIMARY KEY,
    batch_folder    VARCHAR(200),
    table_name      VARCHAR(100),
    file_name       VARCHAR(500),
    rows_loaded     NUMBER DEFAULT 0,
    rows_rejected   NUMBER DEFAULT 0,
    status          VARCHAR(100),
    error_message   VARCHAR(2000),
    load_time       TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- 2. Snowflake Scripting Stored Procedure: SP_LOAD_RAW_FROM_STAGE
-- Loads any new files from @STG_BANK360_RAW/<batch_folder>/ into all 5 RAW tables,
-- handles errors gracefully, and records each run in BANK360.RAW.AUDIT_LOG.
CREATE OR REPLACE PROCEDURE BANK360.RAW.SP_LOAD_RAW_FROM_STAGE(BATCH_FOLDER VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_stage_path      VARCHAR;
    v_copy_sql        VARCHAR;
    v_qid             VARCHAR;
    v_tables_loaded   NUMBER DEFAULT 0;
    v_tables_failed   NUMBER DEFAULT 0;
    v_err_msg         VARCHAR;
BEGIN
    v_stage_path := '@BANK360.RAW.STG_BANK360_RAW/' || TRIM(:BATCH_FOLDER, '/') || '/';

    -- -------------------------------------------------------------------------
    -- 1. RAW_CUSTOMERS
    -- -------------------------------------------------------------------------
    BEGIN
        v_copy_sql := '
            COPY INTO BANK360.RAW.RAW_CUSTOMERS (
                customer_id, name, date_of_birth, city, segment, registration_date,
                source_file, file_row_number, loaded_at
            )
            FROM (
                SELECT $1, $2, TO_DATE($3, ''YYYY-MM-DD''), $4, $5, TO_DATE($6, ''YYYY-MM-DD''),
                       METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
                FROM ' || v_stage_path || '
            )
            PATTERN = ''.*customers.*[.]csv.*''
            FILE_FORMAT = (FORMAT_NAME = ''BANK360.RAW.FF_BANK360_CSV'')
            ON_ERROR = ''CONTINUE''';

        EXECUTE IMMEDIATE :v_copy_sql;
        v_qid := LAST_QUERY_ID();

        BEGIN
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            SELECT
                :BATCH_FOLDER,
                'RAW_CUSTOMERS',
                "file",
                COALESCE("rows_loaded", 0),
                COALESCE("errors_seen", 0),
                "status",
                "first_error",
                CURRENT_TIMESTAMP()
            FROM TABLE(RESULT_SCAN(:v_qid));
        EXCEPTION
            WHEN OTHER THEN
                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
                )
                VALUES (:BATCH_FOLDER, 'RAW_CUSTOMERS', 'N/A', 0, 0, 'NO_NEW_FILES', NULL, CURRENT_TIMESTAMP());
        END;
        v_tables_loaded := v_tables_loaded + 1;
    EXCEPTION
        WHEN OTHER THEN
            v_err_msg := SQLERRM;
            v_tables_failed := v_tables_failed + 1;
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            VALUES (:BATCH_FOLDER, 'RAW_CUSTOMERS', 'N/A', 0, 0, 'FAILED', :v_err_msg, CURRENT_TIMESTAMP());
    END;

    -- -------------------------------------------------------------------------
    -- 2. RAW_BRANCHES
    -- -------------------------------------------------------------------------
    BEGIN
        v_copy_sql := '
            COPY INTO BANK360.RAW.RAW_BRANCHES (
                branch_id, name, city, manager, opening_date,
                source_file, file_row_number, loaded_at
            )
            FROM (
                SELECT $1, $2, $3, $4, TO_DATE($5, ''YYYY-MM-DD''),
                       METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
                FROM ' || v_stage_path || '
            )
            PATTERN = ''.*branches.*[.]csv.*''
            FILE_FORMAT = (FORMAT_NAME = ''BANK360.RAW.FF_BANK360_CSV'')
            ON_ERROR = ''CONTINUE''';

        EXECUTE IMMEDIATE :v_copy_sql;
        v_qid := LAST_QUERY_ID();

        BEGIN
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            SELECT
                :BATCH_FOLDER,
                'RAW_BRANCHES',
                "file",
                COALESCE("rows_loaded", 0),
                COALESCE("errors_seen", 0),
                "status",
                "first_error",
                CURRENT_TIMESTAMP()
            FROM TABLE(RESULT_SCAN(:v_qid));
        EXCEPTION
            WHEN OTHER THEN
                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
                )
                VALUES (:BATCH_FOLDER, 'RAW_BRANCHES', 'N/A', 0, 0, 'NO_NEW_FILES', NULL, CURRENT_TIMESTAMP());
        END;
        v_tables_loaded := v_tables_loaded + 1;
    EXCEPTION
        WHEN OTHER THEN
            v_err_msg := SQLERRM;
            v_tables_failed := v_tables_failed + 1;
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            VALUES (:BATCH_FOLDER, 'RAW_BRANCHES', 'N/A', 0, 0, 'FAILED', :v_err_msg, CURRENT_TIMESTAMP());
    END;

    -- -------------------------------------------------------------------------
    -- 3. RAW_ACCOUNTS
    -- -------------------------------------------------------------------------
    BEGIN
        v_copy_sql := '
            COPY INTO BANK360.RAW.RAW_ACCOUNTS (
                account_id, customer_id, branch_id, account_type, balance, open_date, status,
                source_file, file_row_number, loaded_at
            )
            FROM (
                SELECT $1, $2, $3, $4, TO_DECIMAL($5, 18, 2), TO_DATE($6, ''YYYY-MM-DD''), $7,
                       METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
                FROM ' || v_stage_path || '
            )
            PATTERN = ''.*accounts.*[.]csv.*''
            FILE_FORMAT = (FORMAT_NAME = ''BANK360.RAW.FF_BANK360_CSV'')
            ON_ERROR = ''CONTINUE''';

        EXECUTE IMMEDIATE :v_copy_sql;
        v_qid := LAST_QUERY_ID();

        BEGIN
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            SELECT
                :BATCH_FOLDER,
                'RAW_ACCOUNTS',
                "file",
                COALESCE("rows_loaded", 0),
                COALESCE("errors_seen", 0),
                "status",
                "first_error",
                CURRENT_TIMESTAMP()
            FROM TABLE(RESULT_SCAN(:v_qid));
        EXCEPTION
            WHEN OTHER THEN
                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
                )
                VALUES (:BATCH_FOLDER, 'RAW_ACCOUNTS', 'N/A', 0, 0, 'NO_NEW_FILES', NULL, CURRENT_TIMESTAMP());
        END;
        v_tables_loaded := v_tables_loaded + 1;
    EXCEPTION
        WHEN OTHER THEN
            v_err_msg := SQLERRM;
            v_tables_failed := v_tables_failed + 1;
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            VALUES (:BATCH_FOLDER, 'RAW_ACCOUNTS', 'N/A', 0, 0, 'FAILED', :v_err_msg, CURRENT_TIMESTAMP());
    END;

    -- -------------------------------------------------------------------------
    -- 4. RAW_TRANSACTIONS
    -- -------------------------------------------------------------------------
    BEGIN
        v_copy_sql := '
            COPY INTO BANK360.RAW.RAW_TRANSACTIONS (
                transaction_id, account_id, type, amount, timestamp, channel,
                source_file, file_row_number, loaded_at
            )
            FROM (
                SELECT $1, $2, $3, TO_DECIMAL($4, 18, 2), TO_TIMESTAMP_NTZ($5, ''YYYY-MM-DD HH24:MI:SS''), $6,
                       METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
                FROM ' || v_stage_path || '
            )
            PATTERN = ''.*transactions.*[.]csv.*''
            FILE_FORMAT = (FORMAT_NAME = ''BANK360.RAW.FF_BANK360_CSV'')
            ON_ERROR = ''CONTINUE''';

        EXECUTE IMMEDIATE :v_copy_sql;
        v_qid := LAST_QUERY_ID();

        BEGIN
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            SELECT
                :BATCH_FOLDER,
                'RAW_TRANSACTIONS',
                "file",
                COALESCE("rows_loaded", 0),
                COALESCE("errors_seen", 0),
                "status",
                "first_error",
                CURRENT_TIMESTAMP()
            FROM TABLE(RESULT_SCAN(:v_qid));
        EXCEPTION
            WHEN OTHER THEN
                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
                )
                VALUES (:BATCH_FOLDER, 'RAW_TRANSACTIONS', 'N/A', 0, 0, 'NO_NEW_FILES', NULL, CURRENT_TIMESTAMP());
        END;
        v_tables_loaded := v_tables_loaded + 1;
    EXCEPTION
        WHEN OTHER THEN
            v_err_msg := SQLERRM;
            v_tables_failed := v_tables_failed + 1;
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            VALUES (:BATCH_FOLDER, 'RAW_TRANSACTIONS', 'N/A', 0, 0, 'FAILED', :v_err_msg, CURRENT_TIMESTAMP());
    END;

    -- -------------------------------------------------------------------------
    -- 5. RAW_LOANS
    -- -------------------------------------------------------------------------
    BEGIN
        v_copy_sql := '
            COPY INTO BANK360.RAW.RAW_LOANS (
                loan_id, customer_id, branch_id, loan_type, principal, tenure_months,
                interest_rate, amount_repaid, days_overdue, status, disbursement_date,
                source_file, file_row_number, loaded_at
            )
            FROM (
                SELECT $1, $2, $3, $4, TO_DECIMAL($5, 18, 2), TO_NUMBER($6),
                       TO_DECIMAL($7, 6, 2), TO_DECIMAL($8, 18, 2), TO_NUMBER($9), $10,
                       TO_DATE($11, ''YYYY-MM-DD''),
                       METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
                FROM ' || v_stage_path || '
            )
            PATTERN = ''.*loans.*[.]csv.*''
            FILE_FORMAT = (FORMAT_NAME = ''BANK360.RAW.FF_BANK360_CSV'')
            ON_ERROR = ''CONTINUE''';

        EXECUTE IMMEDIATE :v_copy_sql;
        v_qid := LAST_QUERY_ID();

        BEGIN
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            SELECT
                :BATCH_FOLDER,
                'RAW_LOANS',
                "file",
                COALESCE("rows_loaded", 0),
                COALESCE("errors_seen", 0),
                "status",
                "first_error",
                CURRENT_TIMESTAMP()
            FROM TABLE(RESULT_SCAN(:v_qid));
        EXCEPTION
            WHEN OTHER THEN
                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
                )
                VALUES (:BATCH_FOLDER, 'RAW_LOANS', 'N/A', 0, 0, 'NO_NEW_FILES', NULL, CURRENT_TIMESTAMP());
        END;
        v_tables_loaded := v_tables_loaded + 1;
    EXCEPTION
        WHEN OTHER THEN
            v_err_msg := SQLERRM;
            v_tables_failed := v_tables_failed + 1;
            INSERT INTO BANK360.RAW.AUDIT_LOG (
                batch_folder, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time
            )
            VALUES (:BATCH_FOLDER, 'RAW_LOANS', 'N/A', 0, 0, 'FAILED', :v_err_msg, CURRENT_TIMESTAMP());
    END;

    RETURN 'Batch [' || :BATCH_FOLDER || '] complete. Tables processed: '
        || :v_tables_loaded || ', failed: ' || :v_tables_failed;
END;
$$;

-- Example usage after uploading batch2 files to @STG_BANK360_RAW/batch2/:
-- CALL BANK360.RAW.SP_LOAD_RAW_FROM_STAGE('batch2');
-- SELECT * FROM BANK360.RAW.AUDIT_LOG ORDER BY load_time DESC;
