-- Custom business-rule test 1: Closed accounts must always have a zero balance.
SELECT
    account_id,
    status,
    balance
FROM {{ ref('dim_accounts') }}
WHERE status = 'Closed'
  AND balance <> 0
