with source_data as (
    select *
    from {{ source('bank360_raw', 'accounts') }}
),

cleaned as (
    select
        nullif(trim(account_id), '') as account_id,
        nullif(trim(customer_id), '') as customer_id,
        nullif(trim(branch_id), '') as branch_id,
        case upper(trim(account_type))
            when 'SAVINGS' then 'Savings'
            when 'CURRENT' then 'Current'
            when 'SALARY' then 'Salary'
            when 'FIXED DEPOSIT' then 'Fixed Deposit'
        end as account_type,
        try_to_decimal(balance, 18, 2) as balance,
        try_to_date(open_date, 'YYYY-MM-DD') as open_date,
        case upper(trim(status))
            when 'ACTIVE' then 'Active'
            when 'DORMANT' then 'Dormant'
            when 'CLOSED' then 'Closed'
        end as status,
        source_filename,
        source_row_number
    from source_data
)

select
    account_id,
    customer_id,
    branch_id,
    account_type,
    balance,
    open_date,
    status
from cleaned
qualify row_number() over (
    partition by account_id
    order by source_filename desc, source_row_number desc
) = 1