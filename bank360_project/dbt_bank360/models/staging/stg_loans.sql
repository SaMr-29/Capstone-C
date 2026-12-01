-- Cleans RAW.LOANS: types, canonical loan_type / status values. RAW has one row per loan per batch in which it
-- changed (monthly repayments), so the latest batch wins and gives the current state of each loan.
with source as (
    select * from {{ source('raw', 'loans') }}
),

cleaned as (
    select
        upper(trim(loan_id))                                                                                  as loan_id,
        upper(trim(customer_id))                                                                              as customer_id,
        upper(trim(branch_id))                                                                                as branch_id,
        {{ canonicalize('loan_type', ['Home', 'Personal', 'Auto', 'Education', 'Business']) }}                as loan_type,
        try_cast(trim(principal) as decimal(18, 2))                                                           as principal,
        try_cast(trim(tenure_months) as integer)                                                              as tenure_months,
        try_cast(trim(interest_rate) as decimal(5, 2))                                                        as interest_rate,
        try_cast(trim(amount_repaid) as decimal(18, 2))                                                       as amount_repaid,
        coalesce(try_cast(trim(days_overdue) as integer), 0)                                                  as days_overdue,
        {{ canonicalize('status', ['Active', 'Closed', 'Overdue', 'Defaulted']) }}                            as status,
        try_cast(trim(disbursement_date) as date)                                                             as disbursement_date,
        {{ batch_no('_source_file') }}                                                                        as batch_no,
        _file_row_number,
        _loaded_at
    from source
    where loan_id is not null
)

select * from cleaned
qualify row_number() over (
    partition by loan_id order by batch_no desc, _loaded_at desc, _file_row_number desc
) = 1
