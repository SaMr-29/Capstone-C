SELECT
    {{ dbt_utils.generate_surrogate_key(['c.customer_id']) }} AS customer_sk,
    c.customer_id,
    c.customer_name,
    c.date_of_birth,
    c.age_years,
    c.city,
    c.segment,
    c.registration_date,
    v.total_accounts,
    v.non_closed_accounts,
    v.active_accounts,
    v.total_balance,
    v.avg_balance,
    v.total_transactions,
    v.total_transaction_value,
    v.avg_transaction_amount,
    v.first_transaction_date,
    v.last_transaction_date,
    v.transactions_per_month,
    v.total_loans,
    v.open_loans,
    v.total_loan_principal,
    v.total_loan_repaid,
    v.num_products_held,
    v.value_segment
FROM {{ ref('stg_customers') }} c
LEFT JOIN {{ ref('int_customer_value') }} v
    ON c.customer_id = v.customer_id
