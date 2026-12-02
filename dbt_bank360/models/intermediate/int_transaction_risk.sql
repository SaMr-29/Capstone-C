WITH txn_with_customer AS (
    SELECT
        t.transaction_id,
        t.account_id,
        a.customer_id,
        a.branch_id,
        t.transaction_type,
        t.amount,
        t.transaction_timestamp,
        t.transaction_date,
        t.transaction_month,
        t.transaction_hour,
        t.channel,
        AVG(t.amount) OVER (PARTITION BY a.customer_id) AS customer_avg_amount,
        -- Identify start of any >= 5 transaction burst within 10 minutes (600 seconds)
        CASE
            WHEN DATEDIFF(
                'second',
                t.transaction_timestamp,
                LEAD(t.transaction_timestamp, 4) OVER (
                    PARTITION BY t.account_id
                    ORDER BY t.transaction_timestamp, t.transaction_id
                )
            ) <= 600
            THEN 1
            ELSE 0
        END AS is_burst_window_start
    FROM {{ ref('stg_transactions') }} t
    INNER JOIN {{ ref('stg_accounts') }} a
        ON t.account_id = a.account_id
),

txn_burst_propagated AS (
    SELECT
        *,
        -- Any row within [start .. start + 4] belongs to the burst
        MAX(is_burst_window_start) OVER (
            PARTITION BY account_id
            ORDER BY transaction_timestamp, transaction_id
            ROWS BETWEEN 4 PRECEDING AND CURRENT ROW
        ) AS burst_flag_int
    FROM txn_with_customer
),

flagged AS (
    SELECT
        transaction_id,
        account_id,
        customer_id,
        branch_id,
        transaction_type,
        amount,
        transaction_timestamp,
        transaction_date,
        transaction_month,
        transaction_hour,
        channel,
        CAST(customer_avg_amount AS NUMBER(18, 2)) AS customer_avg_amount,
        (amount > 10 * customer_avg_amount)        AS is_amount_spike,
        (amount >= 500000)                         AS is_very_large_amount,
        (burst_flag_int = 1)                       AS is_burst_activity,
        (transaction_hour < 5)                     AS is_odd_hour
    FROM txn_burst_propagated
),

scored AS (
    SELECT
        *,
        (IFF(is_amount_spike, 1, 0)
         + IFF(is_very_large_amount, 1, 0)
         + IFF(is_burst_activity, 1, 0)
         + IFF(is_odd_hour, 1, 0)) AS fraud_flag_count
    FROM flagged
)

SELECT
    transaction_id,
    account_id,
    customer_id,
    branch_id,
    transaction_type,
    amount,
    transaction_timestamp,
    transaction_date,
    transaction_month,
    transaction_hour,
    channel,
    customer_avg_amount,
    is_amount_spike,
    is_very_large_amount,
    is_burst_activity,
    is_odd_hour,
    fraud_flag_count,
    (fraud_flag_count > 0) AS is_flagged,
    CASE
        WHEN fraud_flag_count >= 2 THEN 'High'
        WHEN fraud_flag_count = 1  THEN 'Medium'
        ELSE 'Low'
    END AS risk_level,
    NULLIF(
        ARRAY_TO_STRING(
            ARRAY_COMPACT(ARRAY_CONSTRUCT(
                IFF(is_amount_spike,      'AMOUNT_SPIKE', NULL),
                IFF(is_very_large_amount, 'VERY_LARGE_AMOUNT', NULL),
                IFF(is_burst_activity,    'BURST_ACTIVITY', NULL),
                IFF(is_odd_hour,          'ODD_HOUR', NULL)
            )),
            ', '
        ),
        ''
    ) AS risk_reasons
FROM scored
