-- Custom business-rule test 4: Loan status must match days_overdue rules.
-- Active/Closed => 0 days; Overdue => 1..180 days; Defaulted => >180 days.
SELECT
    loan_id,
    status,
    days_overdue,
    repayment_ratio
FROM {{ ref('fct_loans') }}
WHERE (status IN ('Active', 'Closed') AND days_overdue <> 0)
   OR (status = 'Overdue' AND (days_overdue < 1 OR days_overdue > 180))
   OR (status = 'Defaulted' AND days_overdue <= 180)
   OR (status = 'Closed' AND repayment_ratio <> 1.0)
