-- Cleans RAW.CUSTOMERS: types, casing/whitespace, NULL city -> 'Unknown', duplicates removed.
-- RAW keeps one row per customer per file; the row from the latest batch wins (so changed segment/city win).
with source as (
    select * from {{ source('raw', 'customers') }}
),

cleaned as (
    select
        upper(trim(customer_id))                                         as customer_id,
        {{ proper_case('trim(name)') }}                                  as customer_name,
        try_cast(trim(date_of_birth) as date)                            as date_of_birth,
        coalesce({{ proper_case("nullif(trim(city), '')") }}, 'Unknown') as city,
        {{ canonicalize('segment', ['Retail', 'Premium', 'Business']) }} as segment,
        try_cast(trim(registration_date) as date)                        as registration_date,
        {{ batch_no('_source_file') }}                                   as batch_no,
        _file_row_number,
        _loaded_at
    from source
    where customer_id is not null
)

select * from cleaned
qualify row_number() over (
    partition by customer_id order by batch_no desc, _loaded_at desc, _file_row_number desc
) = 1
