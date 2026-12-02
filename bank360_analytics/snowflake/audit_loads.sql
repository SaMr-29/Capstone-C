CREATE TABLE IF NOT EXISTS BANK360.RAW.AUDIT_LOG (
    AUDIT_ID NUMBER AUTOINCREMENT START 1 INCREMENT 1,
    RUN_ID VARCHAR NOT NULL,
    TABLE_NAME VARCHAR NOT NULL,
    FILE_NAME VARCHAR NOT NULL,
    ROWS_LOADED NUMBER NOT NULL DEFAULT 0,
    ROWS_REJECTED NUMBER,
    STATUS VARCHAR NOT NULL,
    LOAD_TIME TIMESTAMP_LTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    ERROR_MESSAGE VARCHAR
);

CREATE OR REPLACE PROCEDURE BANK360.RAW.SP_LOAD_BANK360_FILES()
RETURNS VARCHAR
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
DECLARE
    v_run_id VARCHAR;
    v_copy_sql VARCHAR;
    v_copy_results RESULTSET;
    v_result_count NUMBER;
    v_failed_count NUMBER;
    v_table_name VARCHAR;
    v_file_pattern VARCHAR;
    v_file_name VARCHAR;
    v_rows_loaded NUMBER;
    v_rows_rejected NUMBER;
    v_status VARCHAR;
    v_error_message VARCHAR;
    load_config_cursor CURSOR FOR
        SELECT
            column1::VARCHAR AS TABLE_NAME,
            column2::VARCHAR AS FILE_PATTERN,
            column3::VARCHAR AS COLUMN_LIST,
            column4::VARCHAR AS SELECT_LIST
        FROM VALUES
            (
                'BANK360.RAW.RAW_CUSTOMERS',
                '.*customers_batch[0-9]+[.]csv([.]gz)?$',
                'CUSTOMER_ID, NAME, DATE_OF_BIRTH, CITY, SEGMENT, REGISTRATION_DATE, SOURCE_FILENAME, SOURCE_ROW_NUMBER',
                '$1, $2, $3, $4, $5, $6, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER'
            ),
            (
                'BANK360.RAW.RAW_ACCOUNTS',
                '.*accounts_batch[0-9]+[.]csv([.]gz)?$',
                'ACCOUNT_ID, CUSTOMER_ID, BRANCH_ID, ACCOUNT_TYPE, BALANCE, OPEN_DATE, STATUS, SOURCE_FILENAME, SOURCE_ROW_NUMBER',
                '$1, $2, $3, $4, $5, $6, $7, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER'
            ),
            (
                'BANK360.RAW.RAW_TRANSACTIONS',
                '.*transactions_batch[0-9]+[.]csv([.]gz)?$',
                'TRANSACTION_ID, ACCOUNT_ID, "TYPE", AMOUNT, "TIMESTAMP", CHANNEL, SOURCE_FILENAME, SOURCE_ROW_NUMBER',
                '$1, $2, $3, $4, $5, $6, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER'
            ),
            (
                'BANK360.RAW.RAW_LOANS',
                '.*loans_batch[0-9]+[.]csv([.]gz)?$',
                'LOAN_ID, CUSTOMER_ID, BRANCH_ID, LOAN_TYPE, PRINCIPAL, TENURE_MONTHS, INTEREST_RATE, AMOUNT_REPAID, DAYS_OVERDUE, STATUS, DISBURSEMENT_DATE, SOURCE_FILENAME, SOURCE_ROW_NUMBER',
                '$1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER'
            ),
            (
                'BANK360.RAW.RAW_BRANCHES',
                '.*branches_batch[0-9]+[.]csv([.]gz)?$',
                'BRANCH_ID, NAME, CITY, MANAGER, OPENING_DATE, SOURCE_FILENAME, SOURCE_ROW_NUMBER',
                '$1, $2, $3, $4, $5, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER'
            )
    ;
BEGIN
    v_run_id := UUID_STRING();
    v_failed_count := 0;

    FOR load_config IN load_config_cursor DO
        v_result_count := 0;
        v_table_name := load_config.TABLE_NAME;
        v_file_pattern := load_config.FILE_PATTERN;
        v_copy_sql :=
            'COPY INTO ' || v_table_name
            || ' (' || load_config.COLUMN_LIST || ') '
            || 'FROM (SELECT ' || load_config.SELECT_LIST
            || ' FROM @BANK360.RAW.STG_BANK360) '
            || 'FILE_FORMAT = (FORMAT_NAME = BANK360.RAW.FF_CSV) '
            || 'PATTERN = ''' || v_file_pattern || ''' '
            || 'ON_ERROR = ''CONTINUE''';

        BEGIN
            v_copy_results := (EXECUTE IMMEDIATE :v_copy_sql);

            FOR copy_result IN v_copy_results DO
                v_result_count := v_result_count + 1;
                v_status := COALESCE(copy_result."status", 'UNKNOWN');
                IF (UPPER(v_status) LIKE '%0 FILES PROCESSED%') THEN
                    v_file_name := '(no new staged files)';
                    v_rows_loaded := 0;
                    v_rows_rejected := 0;
                    v_status := 'NO_NEW_FILES';
                    v_error_message := NULL;
                ELSE
                    v_file_name := copy_result."file";
                    v_rows_loaded := COALESCE(copy_result."rows_loaded", 0);
                    v_rows_rejected := CASE
                        WHEN UPPER(v_status) LIKE '%SKIP%' THEN 0
                        ELSE GREATEST(
                            COALESCE(copy_result."rows_parsed", 0)
                                - COALESCE(copy_result."rows_loaded", 0),
                            COALESCE(copy_result."errors_seen", 0)
                        )
                    END;
                    v_error_message := copy_result."first_error";
                END IF;

                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    RUN_ID,
                    TABLE_NAME,
                    FILE_NAME,
                    ROWS_LOADED,
                    ROWS_REJECTED,
                    STATUS,
                    ERROR_MESSAGE
                )
                VALUES (
                    :v_run_id,
                    :v_table_name,
                    :v_file_name,
                    :v_rows_loaded,
                    :v_rows_rejected,
                    :v_status,
                    :v_error_message
                );

                IF (
                    v_rows_rejected > 0
                    OR UPPER(v_status) LIKE '%FAIL%'
                ) THEN
                    v_failed_count := v_failed_count + 1;
                END IF;
            END FOR;

            IF (v_result_count = 0) THEN
                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    RUN_ID,
                    TABLE_NAME,
                    FILE_NAME,
                    ROWS_LOADED,
                    ROWS_REJECTED,
                    STATUS
                )
                VALUES (
                    :v_run_id,
                    :v_table_name,
                    '(no new staged files)',
                    0,
                    0,
                    'NO_NEW_FILES'
                );
            END IF;
        EXCEPTION
            WHEN OTHER THEN
                v_failed_count := v_failed_count + 1;
                v_file_name := '(pattern: ' || v_file_pattern || ')';
                v_error_message := SQLERRM;
                INSERT INTO BANK360.RAW.AUDIT_LOG (
                    RUN_ID,
                    TABLE_NAME,
                    FILE_NAME,
                    ROWS_LOADED,
                    ROWS_REJECTED,
                    STATUS,
                    ERROR_MESSAGE
                )
                VALUES (
                    :v_run_id,
                    :v_table_name,
                    :v_file_name,
                    0,
                    NULL,
                    'FAILED',
                    :v_error_message
                );
        END;
    END FOR;

    RETURN 'RUN_ID=' || v_run_id || '; failed file/entity operations=' || v_failed_count;
END;
$$;



CALL BANK360.RAW.SP_LOAD_BANK360_FILES();

SELECT RUN_ID, TABLE_NAME, FILE_NAME, ROWS_LOADED, ROWS_REJECTED,
       STATUS, ERROR_MESSAGE
FROM BANK360.RAW.AUDIT_LOG
ORDER BY AUDIT_ID DESC
LIMIT 10;

EXECUTE TASK BANK360.RAW.TSK_BANK360_LOAD_AUDIT;