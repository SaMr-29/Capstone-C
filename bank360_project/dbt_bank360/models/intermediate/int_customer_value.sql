-- Customer 360 metrics and a lifetime-value proxy (one row per customer).
-- products_held      = open (non-Closed) accounts + open (non-Closed) loans
-- transactions_per_month = total transactions / months in the observation window (customer's first account or the
--                      start of the transaction data, whichever is later, to the end of the data)
-- value_score        = 0.7 x percentile rank of total_balance + 0.3 x percentile rank of transactions_per_month
-- value_segment      = High (score >= 0.8) / Medium (>= 0.4) / Low
with customers as (
    select customer_id from {{ ref('stg_customers') }}
),

accounts as (
    select
        customer_id,
        count(*)                                                                 as total_accounts,
        sum(case when status <> 'Closed' then 1 else 0 end)                      as open_accounts,
        coalesce(sum(case when status <> 'Closed' then balance end), 0)          as total_balance,
        coalesce(avg(case when status <> 'Closed' then balance end), 0)          as average_balance,
        min(open_date)                                                           as first_open_date
    from {{ ref('stg_accounts') }}
    group by customer_id
),

txn as (
    select
        a.customer_id,
        count(*)                                                                 as total_transactions,
        sum(t.amount)                                                            as total_transaction_value
    from {{ ref('stg_transactions') }} t
    join {{ ref('stg_accounts') }} a on t.account_id = a.account_id
    group by a.customer_id
),

bounds as (
    select
        min(cast(transaction_ts as date)) as data_start,
        max(cast(transaction_ts as date)) as data_end
    from {{ ref('stg_transactions') }}
),

loans as (
    select
        customer_id,
        sum(case when status <> 'Closed' then 1 else 0 end)                              as open_loans,
        coalesce(sum(case when status <> 'Closed' then principal - amount_repaid end), 0) as loan_outstanding
    from {{ ref('stg_loans') }}
    group by customer_id
),

joined as (
    select
        c.customer_id,
        coalesce(a.total_accounts, 0)                    as total_accounts,
        coalesce(a.open_accounts, 0)                     as open_accounts,
        coalesce(a.total_balance, 0)                     as total_balance,
        coalesce(a.average_balance, 0)                   as average_balance,
        coalesce(t.total_transactions, 0)                as total_transactions,
        coalesce(t.total_transaction_value, 0)           as total_transaction_value,
        coalesce(l.open_loans, 0)                        as open_loans,
        coalesce(l.loan_outstanding, 0)                  as loan_outstanding,
        greatest(1, datediff('month', coalesce(a.first_open_date, b.data_start), b.data_end) + 1) as observed_months
    from customers c
    left join accounts a on c.customer_id = a.customer_id
    left join txn t      on c.customer_id = t.customer_id
    left join loans l    on c.customer_id = l.customer_id
    cross join bounds b
),

metrics as (
    select
        *,
        round(total_transactions * 1.0 / observed_months, 2)  as transactions_per_month,
        open_accounts + open_loans                            as products_held
    from joined
),

ranked as (
    select
        *,
        percent_rank() over (order by total_balance)          as balance_pctl,
        percent_rank() over (order by transactions_per_month) as activity_pctl
    from metrics
)

select
    customer_id,
    total_accounts,
    open_accounts,
    total_balance,
    average_balance,
    total_transactions,
    total_transaction_value,
    transactions_per_month,
    open_loans,
    loan_outstanding,
    products_held,
    round(0.7 * balance_pctl + 0.3 * activity_pctl, 4)        as value_score,
    case
        when 0.7 * balance_pctl + 0.3 * activity_pctl >= 0.8 then 'High'
        when 0.7 * balance_pctl + 0.3 * activity_pctl >= 0.4 then 'Medium'
        else 'Low'
    end                                                        as value_segment
from ranked
