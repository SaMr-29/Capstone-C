-- Branch KPIs (one row per branch).
--   total_deposits       = sum of balances of non-Closed accounts held at the branch
--   loan_portfolio_size  = outstanding principal of open (non-Closed) loans booked at the branch
--   delinquency_rate     = open loans with days_overdue > 0 / open loans
with accounts as (
    select
        branch_id,
        count(*)                                                              as total_accounts,
        sum(case when status = 'Active' then 1 else 0 end)                    as active_accounts,
        coalesce(sum(case when status <> 'Closed' then balance end), 0)       as total_deposits
    from {{ ref('stg_accounts') }}
    group by branch_id
),

txn as (
    select
        a.branch_id,
        count(*)            as transaction_count,
        sum(t.amount)       as transaction_value
    from {{ ref('stg_transactions') }} t
    join {{ ref('stg_accounts') }} a on t.account_id = a.account_id
    group by a.branch_id
),

loans as (
    select
        branch_id,
        sum(case when status <> 'Closed' then 1 else 0 end)                                   as open_loans,
        coalesce(sum(case when status <> 'Closed' then outstanding_principal end), 0)         as loan_portfolio_size,
        sum(case when status <> 'Closed' and delinquency_flag then 1 else 0 end)              as delinquent_loans
    from {{ ref('int_loan_performance') }}
    group by branch_id
)

select
    b.branch_id,
    coalesce(a.total_accounts, 0)                                             as total_accounts,
    coalesce(a.active_accounts, 0)                                            as active_accounts,
    coalesce(a.total_deposits, 0)                                             as total_deposits,
    coalesce(t.transaction_count, 0)                                          as transaction_count,
    coalesce(t.transaction_value, 0)                                          as transaction_value,
    coalesce(l.open_loans, 0)                                                 as open_loans,
    coalesce(l.loan_portfolio_size, 0)                                        as loan_portfolio_size,
    coalesce(l.delinquent_loans, 0)                                           as delinquent_loans,
    round(coalesce(l.delinquent_loans, 0) * 1.0 / nullif(l.open_loans, 0), 4) as delinquency_rate
from {{ ref('stg_branches') }} b
left join accounts a on b.branch_id = a.branch_id
left join txn t      on b.branch_id = t.branch_id
left join loans l    on b.branch_id = l.branch_id
