# Bank360 analytics

## Audited Snowflake loads

After `snowflake/setup.sql` has created the RAW tables, CSV file format, and named stage:

1. Run `snowflake/audit_loads.sql` to create `BANK360.RAW.AUDIT_LOG` and the `SP_LOAD_BANK360_FILES` procedure.
2. Call the procedure with `CALL BANK360.RAW.SP_LOAD_BANK360_FILES();`.
3. Review its per-file results in `BANK360.RAW.AUDIT_LOG`.

The procedure matches staged files named `*_batchN.csv` (optionally gzipped), records load status and row counts, and uses `ON_ERROR = 'CONTINUE'` so file-level errors can be captured in the audit log. Snowflake's default COPY load history skips files already loaded to the same target table; do not use `FORCE = TRUE` for routine runs.

Because batches 1 and 2 were loaded before this procedure was added, its first call should safely report those files as skipped (or `NO_NEW_FILES`) rather than reloading them.

Example audit review:

```sql
SELECT RUN_ID, TABLE_NAME, FILE_NAME, ROWS_LOADED, ROWS_REJECTED,
       STATUS, LOAD_TIME, ERROR_MESSAGE
FROM BANK360.RAW.AUDIT_LOG
ORDER BY LOAD_TIME DESC, AUDIT_ID DESC;
```

## Monthly load task

After the load procedure is created, run `snowflake/create_load_task.sql` to create and resume `BANK360.RAW.TSK_BANK360_LOAD_AUDIT`. It calls the procedure at 08:00 India time on the first day of each month, using the existing `WH_BANK360` warehouse. The task does not run immediately when resumed; use `EXECUTE TASK BANK360.RAW.TSK_BANK360_LOAD_AUDIT;` for a one-time manual test.