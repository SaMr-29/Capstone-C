with source_data as (
    select *
    from {{ source('bank360_raw', 'branches') }}
),

cleaned as (
    select
        nullif(trim(branch_id), '') as branch_id,
        nullif(trim(name), '') as name,
        nullif(trim(city), '') as city,
        nullif(trim(manager), '') as manager,
        try_to_date(opening_date, 'YYYY-MM-DD') as opening_date,
        source_filename,
        source_row_number
    from source_data
)

select
    branch_id,
    name,
    city,
    manager,
    opening_date
from cleaned
qualify row_number() over (
    partition by branch_id
    order by source_filename desc, source_row_number desc
) = 1