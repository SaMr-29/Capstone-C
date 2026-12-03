-- Business rule: a High risk transaction needs a burst or at least two flags; Low means no flags at all.
select transaction_id, risk_level, flag_count, flag_burst
from {{ ref('fct_transactions') }}
where (risk_level = 'High' and flag_count < 2 and not flag_burst)
   or (risk_level = 'Low'  and flag_count > 0)
