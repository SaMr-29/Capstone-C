WITH customers AS (
    SELECT customer_id, segment, registration_date
    FROM {{ ref('stg_customers') }}
),

dataset_bounds AS (
    SELECT COALESCE(MAX(transaction_date), CURRENT_DATE()) AS as_of_date
    FROM {{ ref('stg_transactions') }}
),

account_agg AS (
    SELECT
        customer_id,
        COUNT(*)                                                AS total_accounts,
        COUNT_IF(status IN ('Active', 'Dormant'))               AS non_closed_accounts,
        COUNT_IF(status = 'Active')                             AS active_accounts,
        COALESCE(SUM(balance), 0)                               AS total_balance,
        COALESCE(AVG(balance), 0)                               AS avg_balance,
        COUNT(DISTINCT CASE WHEN status <> 'Closed' THEN account_type END) AS distinct_account_types
    FROM {{ ref('stg_accounts') }}
    GROUP BY customer_id
),

txn_agg AS (
    SELECT
        a.customer_id,
        COUNT(t.transaction_id)                                 AS total_transactions,
        COALESCE(SUM(t.amount), 0)                              AS total_transaction_value,
        COALESCE(AVG(t.amount), 0)                              AS avg_transaction_amount,
        MIN(t.transaction_date)                                 AS first_transaction_date,
        MAX(t.transaction_date)                                 AS last_transaction_date
    FROM {{ ref('stg_transactions') }} t
    INNER JOIN {{ ref('stg_accounts') }} a
        ON t.account_id = a.account_id
    GROUP BY a.customer_id
),

loan_agg AS (
    SELECT
        customer_id,
        COUNT(*)                                                AS total_loans,
        COUNT_IF(status <> 'Closed')                            AS open_loans,
        COALESCE(SUM(principal), 0)                             AS total_loan_principal,
        COALESCE(SUM(amount_repaid), 0)                         AS total_loan_repaid
    FROM {{ ref('stg_loans') }}
    GROUP BY customer_id
),

combined AS (
    SELECT
        c.customer_id,
        COALESCE(aa.total_accounts, 0)                          AS total_accounts,
        COALESCE(aa.non_closed_accounts, 0)                     AS non_closed_accounts,
        COALESCE(aa.active_accounts, 0)                         AS active_accounts,
        CAST(COALESCE(aa.total_balance, 0) AS NUMBER(18, 2))    AS total_balance,
        CAST(COALESCE(aa.avg_balance, 0) AS NUMBER(18, 2))      AS avg_balance,
        COALESCE(ta.total_transactions, 0)                      AS total_transactions,
        CAST(COALESCE(ta.total_transaction_value, 0) AS NUMBER(18, 2)) AS total_transaction_value,
        CAST(COALESCE(ta.avg_transaction_amount, 0) AS NUMBER(18, 2))  AS avg_transaction_amount,
        ta.first_transaction_date,
        ta.last_transaction_date,
        GREATEST(
            DATEDIFF(
                'month',
                GREATEST(c.registration_date, COALESCE(ta.first_transaction_date, c.registration_date)),
                db.as_of_date
            ) + 1,
            1
        )                                                       AS tenure_active_months,
        ROUND(
            {{ dbt_utils.safe_divide('COALESCE(ta.total_transactions, 0)', 'GREATEST(DATEDIFF(\'month\', GREATEST(c.registration_date, COALESCE(ta.first_transaction_date, c.registration_date)), db.as_of_date) + 1, 1)') }},
            2
        )                                                       AS transactions_per_month,
        COALESCE(la.total_loans, 0)                             AS total_loans,
        COALESCE(la.open_loans, 0)                              AS open_loans,
        CAST(COALESCE(la.total_loan_principal, 0) AS NUMBER(18, 2)) AS total_loan_principal,
        CAST(COALESCE(la.total_loan_repaid, 0) AS NUMBER(18, 2))    AS total_loan_repaid,
        COALESCE(aa.non_closed_accounts, 0) + COALESCE(la.open_loans, 0) AS num_products_held
    FROM customers c
    CROSS JOIN dataset_bounds db
    LEFT JOIN account_agg aa ON c.customer_id = aa.customer_id
    LEFT JOIN txn_agg ta     ON c.customer_id = ta.customer_id
    LEFT JOIN loan_agg la    ON c.customer_id = la.customer_id
)

SELECT
    *,
    CASE
        WHEN num_products_held = 0 AND total_transactions = 0
            THEN 'Inactive'
        WHEN total_balance >= 1000000
          OR (total_balance >= 300000 AND transactions_per_month >= 5 AND num_products_held >= 2)
          OR total_loan_principal >= 5000000
            THEN 'High Value'
        WHEN total_balance >= 100000
          OR (transactions_per_month >= 3 AND num_products_held >= 2)
          OR total_loan_principal >= 1000000
            THEN 'Medium Value'
        ELSE 'Standard'
    END AS value_segment
FROM combined
