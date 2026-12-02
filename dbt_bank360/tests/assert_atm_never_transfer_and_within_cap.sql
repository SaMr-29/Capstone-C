-- Custom business-rule test 3: ATM channel never performs Transfers and is capped at 25,000 INR.
SELECT
    transaction_id,
    channel,
    transaction_type,
    amount
FROM {{ ref('fct_transactions') }}
WHERE channel = 'ATM'
  AND (transaction_type = 'Transfer' OR amount > 25000)
