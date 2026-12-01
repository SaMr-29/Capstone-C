-- Business rule: a Closed loan is fully repaid; no loan has repaid more than its principal.
select loan_id, status, principal, amount_repaid
from {{ ref('fct_loans') }}
where (status = 'Closed' and amount_repaid <> principal)
   or amount_repaid > principal
