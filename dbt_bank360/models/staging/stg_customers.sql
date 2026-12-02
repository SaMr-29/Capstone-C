WITH source_data AS (
    SELECT
        TRIM(customer_id)                               AS customer_id,
        REGEXP_REPLACE(TRIM(name), '\\s+', ' ')         AS customer_name,
        CAST(date_of_birth AS DATE)                     AS date_of_birth,
        COALESCE(NULLIF(TRIM(city), ''), 'Unknown')     AS city,
        CASE UPPER(TRIM(segment))
            WHEN 'RETAIL'   THEN 'Retail'
            WHEN 'PREMIUM'  THEN 'Premium'
            WHEN 'BUSINESS' THEN 'Business'
            ELSE INITCAP(TRIM(segment))
        END                                             AS segment,
        CAST(registration_date AS DATE)                 AS registration_date,
        source_file,
        file_row_number,
        loaded_at
    FROM {{ source('bank360_raw', 'raw_customers') }}
    WHERE customer_id IS NOT NULL
)

SELECT
    customer_id,
    customer_name,
    date_of_birth,
    DATEDIFF('year', date_of_birth, CURRENT_DATE())     AS age_years,
    city,
    segment,
    registration_date,
    loaded_at
FROM source_data
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY customer_id
    ORDER BY loaded_at DESC, source_file DESC, file_row_number DESC
) = 1
