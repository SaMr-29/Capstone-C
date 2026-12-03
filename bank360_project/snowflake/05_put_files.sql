-- =====================================================================================
-- 05_put_files.sql      (run with SnowSQL - PUT does not work in Snowsight worksheets)
--
--   snowsql -c bank360 -o variable_substitution=true -D data_dir=/path/to/bank360_project/data -D batch=1 -f snowflake/05_put_files.sql
--
-- Windows example for data_dir:  -D data_dir=C:/Users/you/bank360_project/data   (use forward slashes)
-- ~/.snowsql/config needs a [connections.bank360] block with accountname, username, password.
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE WAREHOUSE WH_BANK360;
USE SCHEMA BANK360.RAW;

-- AUTO_COMPRESS=FALSE keeps the file names equal to the CSV names (the load patterns rely on that).
-- OVERWRITE=FALSE: never replace a file that is already staged.
PUT file://&data_dir/batch&batch/*.csv @BANK360.RAW.STG_BANK360/batch&batch/ AUTO_COMPRESS=FALSE OVERWRITE=FALSE;

LIST @BANK360.RAW.STG_BANK360/batch&batch/;
