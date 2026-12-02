WITH loans AS (
    SELECT *
    FROM {{ ref('stg_loans') }}
)

SELECT
    loan_id,
    customer_id,
    branch_id,
    loan_type,
    principal,
    tenure_months,
    interest_rate,
    amount_repaid,
    CAST(GREATEST(principal - amount_repaid, 0) AS NUMBER(18, 2)) AS outstanding_principal,
    ROUND({{ dbt_utils.safe_divide('amount_repaid', 'principal') }}, 4) AS repayment_ratio,
    days_overdue,
    status,
    disbursement_date,
    CASE
        WHEN days_overdue = 0               THEN 'Current'
        WHEN days_overdue BETWEEN 1 AND 30  THEN '1-30 Days'
        WHEN days_overdue BETWEEN 31 AND 90 THEN '31-90 Days'
        ELSE '90+ Days'
    END AS overdue_bucket,
    (days_overdue > 0) AS is_delinquent
FROM loans
