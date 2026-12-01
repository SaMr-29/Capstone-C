with source_data as (
    select *
    from {{ source('bank360_raw', 'customers') }}
),

cleaned as (
    select
        nullif(trim(customer_id), '') as customer_id,
        nullif(trim(name), '') as name,
        try_to_date(date_of_birth, 'YYYY-MM-DD') as date_of_birth,
        nullif(trim(city), '') as city,
        case upper(trim(segment))
            when 'RETAIL' then 'Retail'
            when 'PREMIUM' then 'Premium'
            when 'BUSINESS' then 'Business'
        end as segment,
        try_to_date(registration_date, 'YYYY-MM-DD') as registration_date,
        source_filename,
        source_row_number
    from source_data
)

select
    customer_id,
    name,
    date_of_birth,
    city,
    segment,
    registration_date
from cleaned
qualify row_number() over (
    partition by customer_id
    order by source_filename desc, source_row_number desc
) = 1