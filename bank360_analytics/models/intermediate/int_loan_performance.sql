with loans as (
    select *
    from {{ ref('stg_loans') }}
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
    greatest(principal - amount_repaid, 0) as outstanding_principal,
    amount_repaid / nullif(principal, 0) as repayment_ratio,
    days_overdue,
    case
        when days_overdue = 0 then 'Current'
        when days_overdue between 1 and 30 then '1-30 days'
        when days_overdue between 31 and 90 then '31-90 days'
        when days_overdue > 90 then '90+ days'
        else 'Unknown'
    end as overdue_bucket,
    status,
    disbursement_date
from loans