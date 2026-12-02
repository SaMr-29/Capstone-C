{% snapshot snap_accounts %}

{{
    config(
        target_schema='SNAPSHOTS',
        unique_key='account_id',
        strategy='check',
        check_cols=[
            'customer_id',
            'branch_id',
            'account_type',
            'balance',
            'open_date',
            'status'
        ],
        invalidate_hard_deletes=True
    )
}}

select *
from {{ ref('stg_accounts') }}

{% endsnapshot %}