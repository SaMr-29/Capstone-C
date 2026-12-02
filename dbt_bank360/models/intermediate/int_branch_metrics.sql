WITH branches AS (
    SELECT branch_id
    FROM {{ ref('stg_branches') }}
),

account_metrics AS (
    SELECT
        branch_id,
        COUNT(*)                                                    AS total_accounts,
        COUNT_IF(status = 'Active')                                 AS active_accounts,
        COUNT_IF(status = 'Dormant')                                AS dormant_accounts,
        COUNT_IF(status = 'Closed')                                 AS closed_accounts,
        COALESCE(SUM(balance), 0)                                   AS total_account_balance
    FROM {{ ref('stg_accounts') }}
    GROUP BY branch_id
),

txn_metrics AS (
    SELECT
        branch_id,
        COUNT(transaction_id)                                     AS transaction_volume,
        COALESCE(SUM(amount), 0)                                  AS transaction_value,
        COALESCE(SUM(CASE WHEN transaction_type = 'Deposit' THEN amount ELSE 0 END), 0)    AS total_deposit_txn_amount,
        COALESCE(SUM(CASE WHEN transaction_type = 'Withdrawal' THEN amount ELSE 0 END), 0) AS total_withdrawal_txn_amount,
        COALESCE(SUM(CASE WHEN transaction_type = 'Transfer' THEN amount ELSE 0 END), 0)   AS total_transfer_txn_amount,
        COUNT_IF(risk_level = 'High')                             AS high_risk_transactions
    FROM {{ ref('int_transaction_risk') }}
    GROUP BY branch_id
),

loan_metrics AS (
    SELECT
        branch_id,
        COUNT(*)                                                    AS total_loans,
        COUNT_IF(is_delinquent)                                     AS delinquent_loans,
        COALESCE(SUM(principal), 0)                                 AS loan_portfolio_principal,
        COALESCE(SUM(outstanding_principal), 0)                     AS loan_outstanding_principal,
        COALESCE(SUM(amount_repaid), 0)                             AS total_loan_repaid,
        ROUND(COALESCE(AVG(repayment_ratio), 0), 4)                 AS avg_loan_repayment_ratio
    FROM {{ ref('int_loan_performance') }}
    GROUP BY branch_id
)

SELECT
    b.branch_id,
    COALESCE(am.total_accounts, 0)                                  AS total_accounts,
    COALESCE(am.active_accounts, 0)                                 AS active_accounts,
    COALESCE(am.dormant_accounts, 0)                                AS dormant_accounts,
    COALESCE(am.closed_accounts, 0)                                 AS closed_accounts,
    CAST(COALESCE(am.total_account_balance, 0) AS NUMBER(18, 2))    AS total_deposits_balance,
    COALESCE(tm.transaction_volume, 0)                              AS transaction_volume,
    CAST(COALESCE(tm.transaction_value, 0) AS NUMBER(18, 2))        AS transaction_value,
    CAST(COALESCE(tm.total_deposit_txn_amount, 0) AS NUMBER(18, 2)) AS total_deposit_txn_amount,
    CAST(COALESCE(tm.total_withdrawal_txn_amount, 0) AS NUMBER(18, 2)) AS total_withdrawal_txn_amount,
    CAST(COALESCE(tm.total_transfer_txn_amount, 0) AS NUMBER(18, 2))   AS total_transfer_txn_amount,
    COALESCE(tm.high_risk_transactions, 0)                          AS high_risk_transactions,
    COALESCE(lm.total_loans, 0)                                     AS total_loans,
    COALESCE(lm.delinquent_loans, 0)                                AS delinquent_loans,
    CAST(COALESCE(lm.loan_portfolio_principal, 0) AS NUMBER(18, 2)) AS loan_portfolio_principal,
    CAST(COALESCE(lm.loan_outstanding_principal, 0) AS NUMBER(18, 2)) AS loan_outstanding_principal,
    CAST(COALESCE(lm.total_loan_repaid, 0) AS NUMBER(18, 2))        AS total_loan_repaid,
    COALESCE(lm.avg_loan_repayment_ratio, 0)                        AS avg_loan_repayment_ratio,
    ROUND(
        {{ dbt_utils.safe_divide('COALESCE(lm.delinquent_loans, 0)', 'NULLIF(COALESCE(lm.total_loans, 0), 0)') }},
        4
    )                                                               AS delinquency_rate
FROM branches b
LEFT JOIN account_metrics am ON b.branch_id = am.branch_id
LEFT JOIN txn_metrics tm     ON b.branch_id = tm.branch_id
LEFT JOIN loan_metrics lm    ON b.branch_id = lm.branch_id
