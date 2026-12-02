with account_summary as (
    select
        customer_id,
        count(*) as account_count,
        sum(iff(status = 'Active', 1, 0)) as active_account_count,
        sum(balance) as total_account_balance
    from {{ ref('stg_accounts') }}
    group by customer_id
),

transaction_summary as (
    select
        customer_id,
        count(*) as transaction_count,
        sum(amount) as total_transaction_amount,
        sum(iff(risk_level = 'High', 1, 0)) as high_risk_transaction_count,
        min(transaction_timestamp) as first_transaction_timestamp,
        max(transaction_timestamp) as last_transaction_timestamp
    from {{ ref('int_transaction_risk') }}
    group by customer_id
),

loan_summary as (
    select
        customer_id,
        count(*) as loan_count,
        sum(principal) as total_loan_principal,
        sum(amount_repaid) as total_loan_amount_repaid,
        sum(iff(status in ('Overdue', 'Defaulted'), 1, 0)) as delinquent_loan_count
    from {{ ref('int_loan_performance') }}
    group by customer_id
)

select
    customer.customer_id,
    customer.name,
    customer.date_of_birth,
    customer.city,
    customer.segment,
    customer.registration_date,
    coalesce(account_summary.account_count, 0) as account_count,
    coalesce(account_summary.active_account_count, 0) as active_account_count,
    coalesce(account_summary.total_account_balance, 0) as total_account_balance,
    coalesce(transaction_summary.transaction_count, 0) as transaction_count,
    coalesce(transaction_summary.total_transaction_amount, 0) as total_transaction_amount,
    coalesce(transaction_summary.high_risk_transaction_count, 0) as high_risk_transaction_count,
    transaction_summary.first_transaction_timestamp,
    transaction_summary.last_transaction_timestamp,
    coalesce(loan_summary.loan_count, 0) as loan_count,
    coalesce(loan_summary.total_loan_principal, 0) as total_loan_principal,
    coalesce(loan_summary.total_loan_amount_repaid, 0) as total_loan_amount_repaid,
    coalesce(loan_summary.delinquent_loan_count, 0) as delinquent_loan_count
from {{ ref('stg_customers') }} as customer
left join account_summary
    on customer.customer_id = account_summary.customer_id
left join transaction_summary
    on customer.customer_id = transaction_summary.customer_id
left join loan_summary
    on customer.customer_id = loan_summary.customer_id