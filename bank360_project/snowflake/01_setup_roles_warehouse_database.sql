-- =====================================================================================
-- 01_setup_roles_warehouse_database.sql
-- Run in a Snowsight worksheet. Needs ACCOUNTADMIN for the first part only.
-- Creates: ROLE_ENGINEER (read/write), ROLE_ANALYST (read-only on MARTS), WH_BANK360 (X-Small,
-- auto-suspend), database BANK360 and schemas RAW / STAGING / INTERMEDIATE / MARTS.
-- =====================================================================================

-- ---- 1. Roles (SECURITYADMIN) ------------------------------------------------------
USE ROLE SECURITYADMIN;
CREATE ROLE IF NOT EXISTS ROLE_ENGINEER COMMENT = 'Bank360 engineering: read/write on all schemas, owns objects';
CREATE ROLE IF NOT EXISTS ROLE_ANALYST  COMMENT = 'Bank360 analysts: read-only on MARTS';
GRANT ROLE ROLE_ENGINEER TO ROLE SYSADMIN;          -- keep the role hierarchy under SYSADMIN
GRANT ROLE ROLE_ANALYST  TO ROLE SYSADMIN;

-- give both roles to the user running this script (so you can test each one)
SET grant_eng = 'GRANT ROLE ROLE_ENGINEER TO USER "' || CURRENT_USER() || '"';
SET grant_ana = 'GRANT ROLE ROLE_ANALYST TO USER "'  || CURRENT_USER() || '"';
EXECUTE IMMEDIATE $grant_eng;
EXECUTE IMMEDIATE $grant_ana;

-- ---- 2. Account-level privileges (ACCOUNTADMIN) -------------------------------------
USE ROLE ACCOUNTADMIN;
GRANT CREATE WAREHOUSE  ON ACCOUNT TO ROLE ROLE_ENGINEER;
GRANT CREATE DATABASE   ON ACCOUNT TO ROLE ROLE_ENGINEER;
GRANT EXECUTE TASK      ON ACCOUNT TO ROLE ROLE_ENGINEER;   -- required to resume/run tasks
GRANT MONITOR EXECUTION ON ACCOUNT TO ROLE ROLE_ENGINEER;   -- task + query history monitoring

-- Trial-credit safety net: suspend the warehouse if 10 credits are used
CREATE RESOURCE MONITOR IF NOT EXISTS RM_BANK360
  WITH CREDIT_QUOTA = 10
  TRIGGERS ON 80 PERCENT DO NOTIFY
           ON 100 PERCENT DO SUSPEND;

-- ---- 3. Warehouse, database, schemas (owned by ROLE_ENGINEER) -----------------------
USE ROLE ROLE_ENGINEER;

CREATE WAREHOUSE IF NOT EXISTS WH_BANK360
  WAREHOUSE_SIZE      = 'XSMALL'
  AUTO_SUSPEND        = 60            -- seconds idle before suspend
  AUTO_RESUME         = TRUE
  INITIALLY_SUSPENDED = TRUE
  COMMENT             = 'Dedicated Bank360 warehouse';

USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE WH_BANK360 SET RESOURCE_MONITOR = RM_BANK360;
USE ROLE ROLE_ENGINEER;

CREATE DATABASE IF NOT EXISTS BANK360;
CREATE SCHEMA IF NOT EXISTS BANK360.RAW          COMMENT = 'Original CSV data, loaded as-is (VARCHAR) + load metadata';
CREATE SCHEMA IF NOT EXISTS BANK360.STAGING      COMMENT = 'Cleaned and standardised tables (dbt stg_*)';
CREATE SCHEMA IF NOT EXISTS BANK360.INTERMEDIATE COMMENT = 'Derived metrics and business logic (dbt int_*)';
CREATE SCHEMA IF NOT EXISTS BANK360.MARTS        COMMENT = 'Dimensions, facts and snapshots for analytics (dbt dim_/fct_/snap_)';

-- ---- 4. Grants for ROLE_ANALYST: read-only on MARTS, nothing else -------------------
GRANT USAGE ON WAREHOUSE WH_BANK360 TO ROLE ROLE_ANALYST;
GRANT USAGE ON DATABASE  BANK360    TO ROLE ROLE_ANALYST;
GRANT USAGE ON SCHEMA    BANK360.MARTS TO ROLE ROLE_ANALYST;
GRANT SELECT ON ALL    TABLES IN SCHEMA BANK360.MARTS TO ROLE ROLE_ANALYST;
GRANT SELECT ON FUTURE TABLES IN SCHEMA BANK360.MARTS TO ROLE ROLE_ANALYST;   -- dbt rebuilds tables with CREATE OR REPLACE
GRANT SELECT ON ALL    VIEWS  IN SCHEMA BANK360.MARTS TO ROLE ROLE_ANALYST;
GRANT SELECT ON FUTURE VIEWS  IN SCHEMA BANK360.MARTS TO ROLE ROLE_ANALYST;

-- ROLE_ENGINEER already owns the database and schemas, so it has full read/write.
SHOW GRANTS TO ROLE ROLE_ANALYST;
