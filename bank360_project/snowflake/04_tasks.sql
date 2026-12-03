-- =====================================================================================
-- 04_tasks.sql      (run as ROLE_ENGINEER)
-- TSK_LOAD_RAW_DAILY calls SP_LOAD_RAW every day at 02:00 IST. New files that arrived in the stage
-- since the last run are loaded into RAW. dbt is run afterwards from the command line
-- (scripts/run_pipeline.py or `dbt build`), as the project brief requires.
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE SCHEMA BANK360.RAW;

CREATE OR REPLACE TASK BANK360.RAW.TSK_LOAD_RAW_DAILY
  WAREHOUSE = WH_BANK360
  SCHEDULE  = 'USING CRON 0 2 * * * Asia/Kolkata'
  COMMENT   = 'Daily load of newly arrived stage files into RAW'
AS
  CALL BANK360.RAW.SP_LOAD_RAW();

ALTER TASK BANK360.RAW.TSK_LOAD_RAW_DAILY RESUME;     -- tasks are created suspended

-- Run it once now instead of waiting for 02:00 (useful for the batch 2 demo):
EXECUTE TASK BANK360.RAW.TSK_LOAD_RAW_DAILY;

SHOW TASKS IN SCHEMA BANK360.RAW;

-- Suspend when you are not using it, to avoid needless warehouse wake-ups:
-- ALTER TASK BANK360.RAW.TSK_LOAD_RAW_DAILY SUSPEND;
