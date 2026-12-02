WITH source_data AS (
    SELECT
        TRIM(branch_id)                                 AS branch_id,
        REGEXP_REPLACE(TRIM(name), '\\s+', ' ')         AS branch_name,
        COALESCE(NULLIF(TRIM(city), ''), 'Unknown')     AS city,
        REGEXP_REPLACE(TRIM(manager), '\\s+', ' ')      AS manager_name,
        CAST(opening_date AS DATE)                      AS opening_date,
        source_file,
        file_row_number,
        loaded_at
    FROM {{ source('bank360_raw', 'raw_branches') }}
    WHERE branch_id IS NOT NULL
)

SELECT
    branch_id,
    branch_name,
    city,
    manager_name,
    opening_date,
    loaded_at
FROM source_data
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY branch_id
    ORDER BY loaded_at DESC, source_file DESC, file_row_number DESC
) = 1
