WITH txn_summary AS (
    SELECT
        account_id,
        COUNT(*)                  AS total_transactions,
        COALESCE(SUM(amount), 0)  AS total_transaction_amount,
        MAX(transaction_date)     AS last_transaction_date
    FROM {{ ref('stg_transactions') }}
    GROUP BY account_id
)

SELECT
    {{ dbt_utils.generate_surrogate_key(['a.account_id']) }} AS account_sk,
    a.account_id,
    a.customer_id,
    c.customer_name,
    c.segment                                                AS customer_segment,
    a.branch_id,
    b.branch_name,
    b.city                                                   AS branch_city,
    a.account_type,
    a.balance,
    a.open_date,
    a.status,
    COALESCE(ts.total_transactions, 0)                       AS total_transactions,
    CAST(COALESCE(ts.total_transaction_amount, 0) AS NUMBER(18, 2)) AS total_transaction_amount,
    ts.last_transaction_date
FROM {{ ref('stg_accounts') }} a
LEFT JOIN {{ ref('stg_customers') }} c ON a.customer_id = c.customer_id
LEFT JOIN {{ ref('stg_branches') }} b  ON a.branch_id = b.branch_id
LEFT JOIN txn_summary ts               ON a.account_id = ts.account_id
