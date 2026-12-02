SELECT
    {{ dbt_utils.generate_surrogate_key(['b.branch_id']) }} AS branch_sk,
    b.branch_id,
    b.branch_name,
    b.city,
    b.manager_name,
    b.opening_date,
    m.total_accounts,
    m.active_accounts,
    m.dormant_accounts,
    m.closed_accounts,
    m.total_deposits_balance,
    m.transaction_volume,
    m.transaction_value,
    m.total_deposit_txn_amount,
    m.total_withdrawal_txn_amount,
    m.total_transfer_txn_amount,
    m.high_risk_transactions,
    m.total_loans,
    m.delinquent_loans,
    m.loan_portfolio_principal,
    m.loan_outstanding_principal,
    m.total_loan_repaid,
    m.avg_loan_repayment_ratio,
    m.delinquency_rate
FROM {{ ref('stg_branches') }} b
LEFT JOIN {{ ref('int_branch_metrics') }} m
    ON b.branch_id = m.branch_id
