-- Rule-based fraud flags per transaction. Thresholds are dbt vars (dbt_project.yml).
--   flag_amount_spike : amount > spike_multiple x the customer's average transaction amount (all history)
--   flag_very_large   : amount >= very_large_amount
--   flag_burst        : the transaction belongs to a window of burst_window_minutes minutes that contains
--                       at least burst_txn_count transactions on the same account
--   flag_odd_hour     : transaction hour < odd_hour_end (00:00-04:59)
-- risk_level: High = 2+ flags or a burst; Medium = exactly 1 other flag; Low = no flag.
with txns as (
    select
        t.transaction_id,
        t.account_id,
        a.customer_id,
        t.transaction_type,
        t.channel,
        t.amount,
        t.transaction_ts
    from {{ ref('stg_transactions') }} t
    left join {{ ref('stg_accounts') }} a on t.account_id = a.account_id
),

customer_avg as (
    select customer_id, avg(amount) as customer_avg_amount
    from txns
    group by customer_id
),

-- for every transaction: how many transactions on the same account fall into the window that STARTS at it
window_counts as (
    select
        a.transaction_id,
        a.account_id,
        a.transaction_ts,
        count(*) as txns_in_window
    from txns a
    join txns b
      on  a.account_id = b.account_id
      and b.transaction_ts >= a.transaction_ts
      and b.transaction_ts <= {{ ts_plus_minutes('a.transaction_ts', var('burst_window_minutes')) }}
    group by a.transaction_id, a.account_id, a.transaction_ts
),

-- every transaction that sits inside at least one window holding >= burst_txn_count transactions
burst_members as (
    select distinct m.transaction_id
    from window_counts w
    join txns m
      on  m.account_id = w.account_id
      and m.transaction_ts >= w.transaction_ts
      and m.transaction_ts <= {{ ts_plus_minutes('w.transaction_ts', var('burst_window_minutes')) }}
    where w.txns_in_window >= {{ var('burst_txn_count') }}
),

flagged as (
    select
        t.transaction_id,
        t.account_id,
        t.customer_id,
        t.transaction_type,
        t.channel,
        t.amount,
        t.transaction_ts,
        ca.customer_avg_amount,
        round(t.amount / nullif(ca.customer_avg_amount, 0), 2)                                       as amount_to_customer_avg,
        coalesce(t.amount > {{ var('spike_multiple') }} * ca.customer_avg_amount, false)             as flag_amount_spike,
        t.amount >= {{ var('very_large_amount') }}                                                   as flag_very_large,
        b.transaction_id is not null                                                                 as flag_burst,
        extract(hour from t.transaction_ts) < {{ var('odd_hour_end') }}                              as flag_odd_hour
    from txns t
    left join customer_avg ca   on t.customer_id = ca.customer_id
    left join burst_members b   on t.transaction_id = b.transaction_id
)

select
    *,
    (case when flag_amount_spike then 1 else 0 end + case when flag_very_large then 1 else 0 end
     + case when flag_burst then 1 else 0 end + case when flag_odd_hour then 1 else 0 end)           as flag_count,
    case
        when (case when flag_amount_spike then 1 else 0 end + case when flag_very_large then 1 else 0 end
              + case when flag_burst then 1 else 0 end + case when flag_odd_hour then 1 else 0 end) >= 2
             or flag_burst then 'High'
        when (case when flag_amount_spike then 1 else 0 end + case when flag_very_large then 1 else 0 end
              + case when flag_odd_hour then 1 else 0 end) = 1 then 'Medium'
        else 'Low'
    end                                                                                              as risk_level
from flagged
