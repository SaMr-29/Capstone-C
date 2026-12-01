-- Loan performance per loan.
--   repayment_ratio = amount_repaid / principal (amount_repaid is principal repaid, so the ratio is 0..1)
--   overdue_bucket  = current (0) / 1-30 / 31-90 / 90+ days overdue
--   delinquency_flag = days_overdue > 0
select
    l.loan_id,
    l.customer_id,
    l.branch_id,
    l.loan_type,
    l.principal,
    l.tenure_months,
    l.interest_rate,
    l.amount_repaid,
    l.principal - l.amount_repaid                                       as outstanding_principal,
    round(l.amount_repaid / nullif(l.principal, 0), 4)                  as repayment_ratio,
    l.days_overdue,
    case
        when l.days_overdue = 0  then 'current'
        when l.days_overdue <= 30 then '1-30'
        when l.days_overdue <= 90 then '31-90'
        else '90+'
    end                                                                 as overdue_bucket,
    l.days_overdue > 0                                                  as delinquency_flag,
    l.status,
    l.status = 'Defaulted'                                              as is_defaulted,
    l.disbursement_date
from {{ ref('stg_loans') }} l
