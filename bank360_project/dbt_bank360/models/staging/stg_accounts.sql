-- Cleans RAW.ACCOUNTS: types, canonical account_type / status values, duplicates removed (latest batch wins).
with source as (
    select * from {{ source('raw', 'accounts') }}
),

cleaned as (
    select
        upper(trim(account_id))                                                                    as account_id,
        upper(trim(customer_id))                                                                   as customer_id,
        upper(trim(branch_id))                                                                     as branch_id,
        {{ canonicalize('account_type', ['Savings', 'Current', 'Salary', 'Fixed Deposit']) }}      as account_type,
        try_cast(trim(balance) as decimal(18, 2))                                                  as balance,
        try_cast(trim(open_date) as date)                                                          as open_date,
        {{ canonicalize('status', ['Active', 'Dormant', 'Closed']) }}                              as status,
        {{ batch_no('_source_file') }}                                                             as batch_no,
        _file_row_number,
        _loaded_at
    from source
    where account_id is not null
)

select * from cleaned
qualify row_number() over (
    partition by account_id order by batch_no desc, _loaded_at desc, _file_row_number desc
) = 1
