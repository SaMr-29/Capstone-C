{% snapshot snap_accounts %}

{{
    config(
        target_schema='SNAPSHOTS',
        unique_key='account_id',
        strategy='check',
        check_cols=['account_type', 'status'],
        invalidate_hard_deletes=False
    )
}}

SELECT
    account_id,
    customer_id,
    branch_id,
    account_type,
    balance,
    open_date,
    status
FROM {{ ref('stg_accounts') }}

{% endsnapshot %}
