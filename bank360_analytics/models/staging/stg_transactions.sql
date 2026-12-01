with source_data as (
    select *
    from {{ source('bank360_raw', 'transactions') }}
),

cleaned as (
    select
        nullif(trim(transaction_id), '') as transaction_id,
        nullif(trim(account_id), '') as account_id,
        case upper(trim("TYPE"))
            when 'DEPOSIT' then 'Deposit'
            when 'WITHDRAWAL' then 'Withdrawal'
            when 'TRANSFER' then 'Transfer'
        end as transaction_type,
        try_to_decimal(amount, 18, 2) as amount,
        try_to_timestamp_ntz("TIMESTAMP", 'YYYY-MM-DD HH24:MI:SS') as transaction_timestamp,
        case upper(trim(channel))
            when 'ATM' then 'ATM'
            when 'BRANCH' then 'Branch'
            when 'ONLINE' then 'Online'
            when 'MOBILE' then 'Mobile'
        end as channel,
        source_filename,
        source_row_number
    from source_data
)

select
    transaction_id,
    account_id,
    transaction_type,
    amount,
    transaction_timestamp,
    channel
from cleaned
qualify row_number() over (
    partition by transaction_id
    order by source_filename desc, source_row_number desc
) = 1