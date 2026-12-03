-- =====================================================================================
-- 09_verify_snapshots.sql      (run as ROLE_ENGINEER AFTER loading batch 2 and running dbt build)
-- Shows that the snapshots captured the batch 2 changes (see data/_ground_truth/change_log_batch2.csv).
-- Expected: 100 customers and 122 accounts with a superseded (closed) version.
-- =====================================================================================
USE ROLE ROLE_ENGINEER;
USE WAREHOUSE WH_BANK360;

SELECT 'snap_customers' AS snapshot, COUNT(*) AS versions, COUNT_IF(dbt_valid_to IS NOT NULL) AS superseded_versions
FROM BANK360.MARTS.SNAP_CUSTOMERS
UNION ALL
SELECT 'snap_accounts', COUNT(*), COUNT_IF(dbt_valid_to IS NOT NULL) FROM BANK360.MARTS.SNAP_ACCOUNTS;

-- Before / after for customers whose segment or city changed
SELECT customer_id, segment, city, dbt_valid_from, dbt_valid_to,
       IFF(dbt_valid_to IS NULL, 'current', 'previous') AS version
FROM BANK360.MARTS.SNAP_CUSTOMERS
WHERE customer_id IN (SELECT customer_id FROM BANK360.MARTS.SNAP_CUSTOMERS GROUP BY 1 HAVING COUNT(*) > 1)
ORDER BY customer_id, dbt_valid_from
LIMIT 20;

-- Account status transitions
SELECT p.status AS old_status, c.status AS new_status, COUNT(*) AS accounts
FROM BANK360.MARTS.SNAP_ACCOUNTS p
JOIN BANK360.MARTS.SNAP_ACCOUNTS c ON p.account_id = c.account_id AND p.dbt_valid_to = c.dbt_valid_from
WHERE p.status <> c.status
GROUP BY 1, 2 ORDER BY 3 DESC;
-- Expected: Active->Dormant 37, Dormant->Active 47, Active->Closed 18, Dormant->Closed 11
-- (Active/Savings -> Salary/Current type changes show up in the same table with equal old/new status.)

-- Segment migration matrix
SELECT p.segment AS old_segment, c.segment AS new_segment, COUNT(*) AS customers
FROM BANK360.MARTS.SNAP_CUSTOMERS p
JOIN BANK360.MARTS.SNAP_CUSTOMERS c ON p.customer_id = c.customer_id AND p.dbt_valid_to = c.dbt_valid_from
WHERE p.segment <> c.segment
GROUP BY 1, 2 ORDER BY 3 DESC;
