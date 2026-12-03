select
    a.account_id,
    a.customer_id,
    a.branch_id,
    a.account_type,
    a.balance,
    a.open_date,
    a.status,
    c.segment      as customer_segment,
    b.branch_name,
    b.city         as branch_city
from {{ ref('stg_accounts') }} a
left join {{ ref('stg_customers') }} c on a.customer_id = c.customer_id
left join {{ ref('stg_branches') }} b  on a.branch_id = b.branch_id
