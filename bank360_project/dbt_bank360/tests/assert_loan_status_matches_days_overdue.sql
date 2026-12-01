-- Business rule: Active/Closed => 0 days overdue; Overdue => 1..default threshold; Defaulted => above it.
select loan_id, status, days_overdue
from {{ ref('fct_loans') }}
where not (
       (status in ('Active', 'Closed') and days_overdue = 0)
    or (status = 'Overdue'   and days_overdue between 1 and {{ var('default_days_overdue') }})
    or (status = 'Defaulted' and days_overdue > {{ var('default_days_overdue') }})
)
