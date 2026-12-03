select
    p.loan_id,
    p.customer_id,
    p.branch_id,
    c.segment            as customer_segment,
    p.loan_type,
    p.principal,
    p.tenure_months,
    p.interest_rate,
    p.amount_repaid,
    p.outstanding_principal,
    p.repayment_ratio,
    p.days_overdue,
    p.overdue_bucket,
    p.delinquency_flag,
    p.is_defaulted,
    p.status,
    p.disbursement_date
from {{ ref('int_loan_performance') }} p
left join {{ ref('stg_customers') }} c on p.customer_id = c.customer_id
