with transaction_history as (
    select
        txn.transaction_id,
        txn.account_id,
        account.customer_id,
        txn.transaction_type,
        txn.amount,
        txn.transaction_timestamp,
        txn.channel,
        avg(txn.amount) over (
            partition by account.customer_id
        ) as customer_average_transaction_amount,
        count(*) over (
            partition by txn.account_id
            order by txn.transaction_timestamp
            range between interval '10 minutes' preceding and current row
        ) as account_transactions_last_10_minutes
    from {{ ref('stg_transactions') }} as txn
    left join {{ ref('stg_accounts') }} as account
        on txn.account_id = account.account_id
),

risk_flags as (
    select
        *,
        amount > customer_average_transaction_amount * 10 as is_amount_spike,
        amount >= 500000 as is_very_large_amount,
        date_part(hour, transaction_timestamp) < 5 as is_odd_hour,
        account_transactions_last_10_minutes >= 5 as is_transaction_burst
    from transaction_history
),

scored as (
    select
        *,
        iff(is_amount_spike, 1, 0)
            + iff(is_very_large_amount, 1, 0)
            + iff(is_odd_hour, 1, 0)
            + iff(is_transaction_burst, 1, 0) as risk_flag_count
    from risk_flags
)

select
    transaction_id,
    account_id,
    customer_id,
    transaction_type,
    amount,
    transaction_timestamp,
    channel,
    customer_average_transaction_amount,
    account_transactions_last_10_minutes,
    is_amount_spike,
    is_very_large_amount,
    is_odd_hour,
    is_transaction_burst,
    risk_flag_count,
    case
        when risk_flag_count >= 2 then 'High'
        when risk_flag_count = 1 then 'Medium'
        else 'Low'
    end as risk_level
from scored