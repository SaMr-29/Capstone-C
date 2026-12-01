{% snapshot snap_accounts %}
{{
    config(
        target_schema='marts',
        unique_key='account_id',
        strategy='check',
        check_cols=['account_type', 'status']
    )
}}
-- Slowly changing dimension: a new version row is written whenever account_type or status changes.
select account_id, customer_id, branch_id, account_type, status, open_date
from {{ ref('stg_accounts') }}
{% endsnapshot %}
