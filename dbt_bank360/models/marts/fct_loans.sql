SELECT
    {{ dbt_utils.generate_surrogate_key(['lp.loan_id']) }} AS loan_sk,
    lp.loan_id,
    lp.customer_id,
    c.customer_name,
    c.segment                                              AS customer_segment,
    lp.branch_id,
    b.branch_name,
    b.city                                                 AS branch_city,
    lp.loan_type,
    lp.principal,
    lp.tenure_months,
    lp.interest_rate,
    lp.amount_repaid,
    lp.outstanding_principal,
    lp.repayment_ratio,
    lp.days_overdue,
    lp.overdue_bucket,
    lp.is_delinquent,
    lp.status,
    lp.disbursement_date
FROM {{ ref('int_loan_performance') }} lp
LEFT JOIN {{ ref('stg_customers') }} c ON lp.customer_id = c.customer_id
LEFT JOIN {{ ref('stg_branches') }} b  ON lp.branch_id = b.branch_id
