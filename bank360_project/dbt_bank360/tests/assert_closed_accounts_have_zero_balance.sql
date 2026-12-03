-- Business rule: a Closed account cannot hold money.
select account_id, status, balance
from {{ ref('dim_accounts') }}
where status = 'Closed' and balance <> 0
