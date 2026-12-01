-- Cleans RAW.BRANCHES (latest batch wins, so a manager change replaces the old row).
with source as (
    select * from {{ source('raw', 'branches') }}
),

cleaned as (
    select
        upper(trim(branch_id))                  as branch_id,
        trim(name)                              as branch_name,
        {{ proper_case('trim(city)') }}         as city,
        {{ proper_case('trim(manager)') }}      as manager,
        try_cast(trim(opening_date) as date)    as opening_date,
        {{ batch_no('_source_file') }}          as batch_no,
        _file_row_number,
        _loaded_at
    from source
    where branch_id is not null
)

select * from cleaned
qualify row_number() over (
    partition by branch_id order by batch_no desc, _loaded_at desc, _file_row_number desc
) = 1
