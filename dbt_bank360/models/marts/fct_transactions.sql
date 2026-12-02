SELECT
    {{ dbt_utils.generate_surrogate_key(['r.transaction_id']) }} AS transaction_sk,
    r.transaction_id,
    r.account_id,
    r.customer_id,
    c.segment                                                    AS customer_segment,
    r.branch_id,
    b.branch_name,
    b.city                                                       AS branch_city,
    a.account_type,
    r.transaction_type,
    r.channel,
    r.amount,
    r.transaction_timestamp,
    r.transaction_date,
    r.transaction_month,
    r.transaction_hour,
    r.customer_avg_amount,
    r.is_amount_spike,
    r.is_very_large_amount,
    r.is_burst_activity,
    r.is_odd_hour,
    r.fraud_flag_count,
    r.is_flagged,
    r.risk_level,
    r.risk_reasons
FROM {{ ref('int_transaction_risk') }} r
LEFT JOIN {{ ref('stg_accounts') }} a  ON r.account_id = a.account_id
LEFT JOIN {{ ref('stg_customers') }} c ON r.customer_id = c.customer_id
LEFT JOIN {{ ref('stg_branches') }} b  ON r.branch_id = b.branch_id
