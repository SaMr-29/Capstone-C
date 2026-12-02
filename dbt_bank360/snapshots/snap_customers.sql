{% snapshot snap_customers %}

{{
    config(
        target_schema='SNAPSHOTS',
        unique_key='customer_id',
        strategy='check',
        check_cols=['segment', 'city'],
        invalidate_hard_deletes=False
    )
}}

SELECT
    customer_id,
    customer_name,
    date_of_birth,
    city,
    segment,
    registration_date
FROM {{ ref('stg_customers') }}

{% endsnapshot %}
