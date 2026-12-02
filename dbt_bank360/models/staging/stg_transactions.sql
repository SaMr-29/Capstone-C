WITH source_data AS (
    SELECT
        TRIM(transaction_id)                            AS transaction_id,
        TRIM(account_id)                                AS account_id,
        CASE UPPER(TRIM(type))
            WHEN 'DEPOSIT'    THEN 'Deposit'
            WHEN 'WITHDRAWAL' THEN 'Withdrawal'
            WHEN 'TRANSFER'   THEN 'Transfer'
            ELSE INITCAP(TRIM(type))
        END                                             AS transaction_type,
        CAST(amount AS NUMBER(18, 2))                   AS amount,
        CAST(timestamp AS TIMESTAMP_NTZ)                AS transaction_timestamp,
        CAST(timestamp AS DATE)                         AS transaction_date,
        DATE_TRUNC('month', CAST(timestamp AS DATE))    AS transaction_month,
        EXTRACT(HOUR FROM CAST(timestamp AS TIMESTAMP_NTZ)) AS transaction_hour,
        CASE UPPER(TRIM(channel))
            WHEN 'ATM'    THEN 'ATM'
            WHEN 'BRANCH' THEN 'Branch'
            WHEN 'ONLINE' THEN 'Online'
            WHEN 'MOBILE' THEN 'Mobile'
            ELSE INITCAP(TRIM(channel))
        END                                             AS channel,
        source_file,
        file_row_number,
        loaded_at
    FROM {{ source('bank360_raw', 'raw_transactions') }}
    WHERE transaction_id IS NOT NULL
)

SELECT
    transaction_id,
    account_id,
    transaction_type,
    amount,
    transaction_timestamp,
    transaction_date,
    transaction_month,
    transaction_hour,
    channel,
    loaded_at
FROM source_data
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY transaction_id
    ORDER BY loaded_at DESC, source_file DESC, file_row_number DESC
) = 1
