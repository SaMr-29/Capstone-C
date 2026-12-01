-- Business rule: a transaction cannot happen before its account was opened.
select t.transaction_id, t.transaction_date, a.open_date
from {{ ref('fct_transactions') }} t
join {{ ref('dim_accounts') }} a on t.account_id = a.account_id
where t.transaction_date < a.open_date
