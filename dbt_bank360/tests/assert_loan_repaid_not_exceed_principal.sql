-- Custom business-rule test 2: Amount repaid must be between 0 and principal.
SELECT
    loan_id,
    principal,
    amount_repaid
FROM {{ ref('fct_loans') }}
WHERE amount_repaid < 0
   OR amount_repaid > principal
