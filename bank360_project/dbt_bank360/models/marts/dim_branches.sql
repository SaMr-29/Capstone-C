select
    b.branch_id,
    b.branch_name,
    b.city,
    b.manager,
    b.opening_date,
    m.total_accounts,
    m.active_accounts,
    m.total_deposits,
    m.transaction_count,
    m.transaction_value,
    m.open_loans,
    m.loan_portfolio_size,
    m.delinquent_loans,
    m.delinquency_rate
from {{ ref('stg_branches') }} b
left join {{ ref('int_branch_metrics') }} m on b.branch_id = m.branch_id
