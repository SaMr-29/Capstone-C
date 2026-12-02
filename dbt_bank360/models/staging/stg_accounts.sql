WITH source_data AS (
    SELECT
        TRIM(account_id)                                AS account_id,
        TRIM(customer_id)                               AS customer_id,
        TRIM(branch_id)                                 AS branch_id,
        CASE UPPER(TRIM(account_type))
            WHEN 'SAVINGS'       THEN 'Savings'
            WHEN 'CURRENT'       THEN 'Current'
            WHEN 'SALARY'        THEN 'Salary'
            WHEN 'FIXED DEPOSIT' THEN 'Fixed Deposit'
            ELSE INITCAP(TRIM(account_type))
        END                                             AS account_type,
        CAST(COALESCE(balance, 0) AS NUMBER(18, 2))     AS balance,
        CAST(open_date AS DATE)                         AS open_date,
        CASE UPPER(TRIM(status))
            WHEN 'ACTIVE'  THEN 'Active'
            WHEN 'DORMANT' THEN 'Dormant'
            WHEN 'CLOSED'  THEN 'Closed'
            ELSE INITCAP(TRIM(status))
        END                                             AS status,
        source_file,
        file_row_number,
        loaded_at
    FROM {{ source('bank360_raw', 'raw_accounts') }}
    WHERE account_id IS NOT NULL
)

SELECT
    account_id,
    customer_id,
    branch_id,
    account_type,
    balance,
    open_date,
    status,
    loaded_at
FROM source_data
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY account_id
    ORDER BY loaded_at DESC, source_file DESC, file_row_number DESC
) = 1
