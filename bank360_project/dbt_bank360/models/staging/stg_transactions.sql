-- Cleans RAW.TRANSACTIONS: types, canonical type / channel values, exact duplicates removed.
with source as (
    select * from {{ source('raw', 'transactions') }}
),

cleaned as (
    select
        upper(trim(transaction_id))                                                       as transaction_id,
        upper(trim(account_id))                                                           as account_id,
        {{ canonicalize('txn_type', ['Deposit', 'Withdrawal', 'Transfer']) }}             as transaction_type,
        try_cast(trim(amount) as decimal(18, 2))                                          as amount,
        try_cast(trim(txn_timestamp) as timestamp)                                        as transaction_ts,
        {{ canonicalize('channel', ['ATM', 'Branch', 'Online', 'Mobile']) }}              as channel,
        {{ batch_no('_source_file') }}                                                    as batch_no,
        _file_row_number,
        _loaded_at
    from source
    where transaction_id is not null
)

select * from cleaned
qualify row_number() over (
    partition by transaction_id order by batch_no desc, _loaded_at desc, _file_row_number desc
) = 1
