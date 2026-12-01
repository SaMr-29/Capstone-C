select
    c.customer_id,
    c.customer_name,
    c.date_of_birth,
    c.city,
    c.segment,
    c.registration_date,
    v.total_accounts,
    v.open_accounts,
    v.total_balance,
    v.average_balance,
    v.total_transactions,
    v.total_transaction_value,
    v.transactions_per_month,
    v.open_loans,
    v.loan_outstanding,
    v.products_held,
    v.value_score,
    v.value_segment
from {{ ref('stg_customers') }} c
left join {{ ref('int_customer_value') }} v on c.customer_id = v.customer_id
