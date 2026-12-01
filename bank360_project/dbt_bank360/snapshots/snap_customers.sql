{% snapshot snap_customers %}
{{
    config(
        target_schema='marts',
        unique_key='customer_id',
        strategy='check',
        check_cols=['segment', 'city']
    )
}}
-- Slowly changing dimension: a new version row is written whenever segment or city changes.
-- dbt_valid_from / dbt_valid_to are the run times at which dbt saw the change (not business dates).
select customer_id, customer_name, date_of_birth, city, segment, registration_date
from {{ ref('stg_customers') }}
{% endsnapshot %}
