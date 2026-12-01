select
    r.transaction_id,
    r.account_id,
    r.customer_id,
    a.branch_id,
    c.segment                                         as customer_segment,
    r.transaction_type,
    r.channel,
    r.amount,
    r.transaction_ts,
    cast(r.transaction_ts as date)                    as transaction_date,
    cast(date_trunc('month', r.transaction_ts) as date) as transaction_month,
    extract(hour from r.transaction_ts)               as transaction_hour,
    r.customer_avg_amount,
    r.amount_to_customer_avg,
    r.flag_amount_spike,
    r.flag_very_large,
    r.flag_burst,
    r.flag_odd_hour,
    r.flag_count,
    r.risk_level
from {{ ref('int_transaction_risk') }} r
left join {{ ref('stg_accounts') }} a   on r.account_id = a.account_id
left join {{ ref('stg_customers') }} c  on r.customer_id = c.customer_id
