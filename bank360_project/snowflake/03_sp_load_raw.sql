-- =====================================================================================
-- 03_sp_load_raw.sql      (run as ROLE_ENGINEER)
-- SP_LOAD_RAW: loads NEW files from @STG_BANK360 into the RAW tables.
--  * COPY INTO remembers which files it already loaded (64 days), so only new files are picked up.
--  * ON_ERROR = CONTINUE: bad rows are rejected and counted, good rows still load.
--  * Every table/file per run is written to RAW.AUDIT_LOG (table, file, rows loaded, rows rejected,
--    status, load time). A table-level failure is logged as FAILED and the procedure raises an
--    error at the end so the task shows FAILED in task history.
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE WAREHOUSE WH_BANK360;

CREATE OR REPLACE PROCEDURE BANK360.RAW.SP_LOAD_RAW()
RETURNS VARCHAR
LANGUAGE SQL
EXECUTE AS OWNER
AS
$$
DECLARE
    v_run_id   VARCHAR DEFAULT UUID_STRING();
    v_table    VARCHAR;
    v_pattern  VARCHAR;
    v_cols     VARCHAR;
    v_select   VARCHAR;
    v_sql      VARCHAR;
    v_msg      VARCHAR;
    v_failed   INTEGER DEFAULT 0;
    v_tables   INTEGER DEFAULT 0;
    load_failed EXCEPTION (-20001, 'One or more tables failed to load - see BANK360.RAW.AUDIT_LOG');
    c_cfg CURSOR FOR
        SELECT table_name, file_pattern, column_list, select_list
        FROM BANK360.RAW.LOAD_CONFIG ORDER BY load_order;
BEGIN
    FOR r IN c_cfg DO
        v_table   := r.table_name;
        v_pattern := r.file_pattern;
        v_cols    := r.column_list;
        v_select  := r.select_list;
        v_tables  := v_tables + 1;
        BEGIN
            v_sql := 'COPY INTO BANK360.RAW.' || v_table || ' (' || v_cols || ', _source_file, _file_row_number) '
                  || 'FROM (SELECT ' || v_select || ', METADATA$FILENAME, METADATA$FILE_ROW_NUMBER FROM @BANK360.RAW.STG_BANK360) '
                  || 'PATTERN = ''' || v_pattern || ''' '
                  || 'FILE_FORMAT = (FORMAT_NAME = ''BANK360.RAW.FF_BANK360_CSV'') '
                  || 'ON_ERROR = CONTINUE';
            EXECUTE IMMEDIATE :v_sql;

            -- The COPY result has one row per file (or one "0 files processed" row), so read it
            -- shape-agnostically through OBJECT_CONSTRUCT.
            INSERT INTO BANK360.RAW.AUDIT_LOG (run_id, table_name, file_name, rows_loaded, rows_rejected, status, error_message)
            SELECT :v_run_id,
                   :v_table,
                   COALESCE(o:"file"::VARCHAR, '(no new files)'),
                   COALESCE(o:"rows_loaded"::NUMBER, 0),
                   COALESCE(o:"errors_seen"::NUMBER, 0),
                   CASE WHEN o:"file" IS NULL THEN 'NO_NEW_FILES' ELSE o:"status"::VARCHAR END,
                   o:"first_error"::VARCHAR
            FROM (SELECT OBJECT_CONSTRUCT(*) AS o FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())));
        EXCEPTION
            WHEN OTHER THEN
                v_msg    := SQLERRM;
                v_failed := v_failed + 1;
                INSERT INTO BANK360.RAW.AUDIT_LOG (run_id, table_name, file_name, rows_loaded, rows_rejected, status, error_message)
                VALUES (:v_run_id, :v_table, NULL, 0, 0, 'FAILED', :v_msg);
        END;
    END FOR;

    IF (v_failed > 0) THEN
        RAISE load_failed;
    END IF;
    RETURN 'Run ' || v_run_id || ': ' || v_tables || ' tables processed, 0 failed';
END;
$$;

-- Dry-run check: calling it with an empty stage logs NO_NEW_FILES rows, it does not fail.
-- CALL BANK360.RAW.SP_LOAD_RAW();
