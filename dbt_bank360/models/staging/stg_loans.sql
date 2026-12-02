WITH source_data AS (
    SELECT
        TRIM(loan_id)                                   AS loan_id,
        TRIM(customer_id)                               AS customer_id,
        TRIM(branch_id)                                 AS branch_id,
        CASE UPPER(TRIM(loan_type))
            WHEN 'HOME'      THEN 'Home'
            WHEN 'PERSONAL'  THEN 'Personal'
            WHEN 'AUTO'      THEN 'Auto'
            WHEN 'EDUCATION' THEN 'Education'
            WHEN 'BUSINESS'  THEN 'Business'
            ELSE INITCAP(TRIM(loan_type))
        END                                             AS loan_type,
        CAST(principal AS NUMBER(18, 2))                AS principal,
        CAST(tenure_months AS NUMBER(10, 0))            AS tenure_months,
        CAST(interest_rate AS NUMBER(6, 2))             AS interest_rate,
        CAST(COALESCE(amount_repaid, 0) AS NUMBER(18, 2)) AS amount_repaid,
        CAST(COALESCE(days_overdue, 0) AS NUMBER(10, 0))  AS days_overdue,
        CASE UPPER(TRIM(status))
            WHEN 'ACTIVE'    THEN 'Active'
            WHEN 'CLOSED'    THEN 'Closed'
            WHEN 'OVERDUE'   THEN 'Overdue'
            WHEN 'DEFAULTED' THEN 'Defaulted'
            ELSE INITCAP(TRIM(status))
        END                                             AS status,
        CAST(disbursement_date AS DATE)                 AS disbursement_date,
        source_file,
        file_row_number,
        loaded_at
    FROM {{ source('bank360_raw', 'raw_loans') }}
    WHERE loan_id IS NOT NULL
)

SELECT
    loan_id,
    customer_id,
    branch_id,
    loan_type,
    principal,
    tenure_months,
    interest_rate,
    amount_repaid,
    days_overdue,
    status,
    disbursement_date,
    loaded_at
FROM source_data
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY loan_id
    ORDER BY loaded_at DESC, source_file DESC, file_row_number DESC
) = 1
