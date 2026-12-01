with source_data as (
    select *
    from {{ source('bank360_raw', 'loans') }}
),

cleaned as (
    select
        nullif(trim(loan_id), '') as loan_id,
        nullif(trim(customer_id), '') as customer_id,
        nullif(trim(branch_id), '') as branch_id,
        case upper(trim(loan_type))
            when 'HOME' then 'Home'
            when 'PERSONAL' then 'Personal'
            when 'AUTO' then 'Auto'
            when 'EDUCATION' then 'Education'
            when 'BUSINESS' then 'Business'
        end as loan_type,
        try_to_decimal(principal, 18, 2) as principal,
        try_to_number(tenure_months) as tenure_months,
        try_to_decimal(interest_rate, 8, 4) as interest_rate,
        try_to_decimal(amount_repaid, 18, 2) as amount_repaid,
        try_to_number(days_overdue) as days_overdue,
        case upper(trim(status))
            when 'ACTIVE' then 'Active'
            when 'CLOSED' then 'Closed'
            when 'OVERDUE' then 'Overdue'
            when 'DEFAULTED' then 'Defaulted'
        end as status,
        try_to_date(disbursement_date, 'YYYY-MM-DD') as disbursement_date,
        source_filename,
        source_row_number
    from source_data
)

select
    loan_id,
    customer_id,
    branch_id,
    loan_type,
    principal,
    tenure_months,
    interest_rate,
    amount_repaid,
    days_overdue,
    status,
    disbursement_date
from cleaned
qualify row_number() over (
    partition by loan_id
    order by source_filename desc, source_row_number desc
) = 1