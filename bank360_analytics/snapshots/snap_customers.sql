{% snapshot snap_customers %}

{{
    config(
        target_schema='SNAPSHOTS',
        unique_key='customer_id',
        strategy='check',
        check_cols=[
            'name',
            'date_of_birth',
            'city',
            'segment',
            'registration_date'
        ],
        invalidate_hard_deletes=True
    )
}}

select *
from {{ ref('stg_customers') }}

{% endsnapshot %}