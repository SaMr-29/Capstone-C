# Data dictionary

Generated from the dbt YAML files by `scripts/generate_data_dictionary.py`. Currency is INR. Test names are the dbt tests applied to the column.

## RAW layer (schema RAW) - loaded as-is

All business columns are `VARCHAR`; every RAW table also has `_source_file`, `_file_row_number`, `_loaded_at`.

| Table | Columns |
|---|---|
| RAW.CUSTOMERS | customer_id, name, date_of_birth, city, segment, registration_date |
| RAW.ACCOUNTS | account_id, customer_id, branch_id, account_type, balance, open_date, status |
| RAW.TRANSACTIONS | transaction_id, account_id, txn_type, amount, txn_timestamp, channel |
| RAW.LOANS | loan_id, customer_id, branch_id, loan_type, principal, tenure_months, interest_rate, amount_repaid, days_overdue, status, disbursement_date |
| RAW.BRANCHES | branch_id, name, city, manager, opening_date |
| RAW.AUDIT_LOG | run_id, table_name, file_name, rows_loaded, rows_rejected, status, error_message, load_time |
| RAW.LOAD_CONFIG | load_order, table_name, file_pattern, column_list, select_list |

`txn_type` / `txn_timestamp` are the CSV columns `type` / `timestamp`, renamed because those are SQL keywords.

## Staging (schema STAGING)

### stg_customers

One clean row per customer (latest batch wins). Casing/whitespace standardised, NULL city -> 'Unknown'.

| Column | Description | Tests |
|---|---|---|
| `customer_id` | Primary key (CUST000001 format). | unique, not_null |
| `customer_name` | Customer name in Title Case. | not_null |
| `date_of_birth` | Date of birth. | not_null |
| `city` | City of residence; 'Unknown' when missing in the source. | not_null, accepted_values |
| `segment` | Customer segment. | not_null, accepted_values |
| `registration_date` | Date the customer registered with the bank. | not_null |
| `batch_no` | Batch number of the source file this row came from. |  |
| `_file_row_number` | Row number inside the source file (tie-breaker). |  |
| `_loaded_at` | When the row was loaded into RAW. |  |

### stg_accounts

One clean row per account (latest batch wins).

| Column | Description | Tests |
|---|---|---|
| `account_id` | Primary key (ACC00000001 format). | unique, not_null |
| `customer_id` | Owner of the account. | not_null, relationships |
| `branch_id` | Branch that holds the account. | not_null, relationships |
| `account_type` | Savings, Current, Salary or Fixed Deposit. | not_null, accepted_values |
| `balance` | Point-in-time balance in INR. | not_null, accepted_range |
| `open_date` | Date the account was opened. | not_null |
| `status` | Active, Dormant or Closed. | not_null, accepted_values |
| `batch_no` | Batch number of the source file. |  |
| `_file_row_number` | Row number inside the source file. |  |
| `_loaded_at` | When the row was loaded into RAW. |  |

### stg_transactions

One clean row per transaction (exact duplicates removed).

| Column | Description | Tests |
|---|---|---|
| `transaction_id` | Primary key (TXN00000001 format). | unique, not_null |
| `account_id` | Account the transaction belongs to. | not_null, relationships |
| `transaction_type` | Deposit, Withdrawal or Transfer. | not_null, accepted_values |
| `amount` | Transaction amount in INR, always > 0. | not_null, accepted_range |
| `transaction_ts` | Transaction timestamp (no timezone). | not_null |
| `channel` | ATM, Branch, Online or Mobile. | not_null, accepted_values |
| `batch_no` | Batch number of the source file. |  |
| `_file_row_number` | Row number inside the source file. |  |
| `_loaded_at` | When the row was loaded into RAW. |  |

### stg_loans

One clean row per loan: the current state from the latest batch.

| Column | Description | Tests |
|---|---|---|
| `loan_id` | Primary key (LN000001 format). | unique, not_null |
| `customer_id` | Borrower. | not_null, relationships |
| `branch_id` | Branch that booked the loan. | not_null, relationships |
| `loan_type` | Home, Personal, Auto, Education or Business. | not_null, accepted_values |
| `principal` | Amount disbursed, INR. | not_null, accepted_range |
| `tenure_months` | Loan tenure in months. | not_null, accepted_range |
| `interest_rate` | Annual interest rate in percent. | not_null, accepted_range |
| `amount_repaid` | Principal repaid so far, INR (not total cash paid). | not_null, accepted_range |
| `days_overdue` | Days the oldest unpaid instalment is overdue (0 = current). | not_null, accepted_range |
| `status` | Active, Closed, Overdue or Defaulted. | not_null, accepted_values |
| `disbursement_date` | Date the loan was disbursed. | not_null |
| `batch_no` | Batch number of the source file. |  |
| `_file_row_number` | Row number inside the source file. |  |
| `_loaded_at` | When the row was loaded into RAW. |  |

### stg_branches

One clean row per branch (latest batch wins).

| Column | Description | Tests |
|---|---|---|
| `branch_id` | Primary key (BR001 format). | unique, not_null |
| `branch_name` | Branch name. | not_null |
| `city` | Branch city. | not_null |
| `manager` | Branch manager. | not_null |
| `opening_date` | Date the branch opened. | not_null |
| `batch_no` | Batch number of the source file. |  |
| `_file_row_number` | Row number inside the source file. |  |
| `_loaded_at` | When the row was loaded into RAW. |  |

## Intermediate (schema INTERMEDIATE)

### int_customer_value

Customer 360 metrics and a lifetime-value proxy, one row per customer.

| Column | Description | Tests |
|---|---|---|
| `customer_id` | Primary key. | unique, not_null |
| `total_accounts` | All accounts ever opened, including Closed. |  |
| `open_accounts` | Accounts that are not Closed. |  |
| `total_balance` | Sum of balances of non-Closed accounts (INR). | accepted_range |
| `average_balance` | Average balance across non-Closed accounts (INR). |  |
| `total_transactions` | Number of transactions on the customer's accounts. |  |
| `total_transaction_value` | Sum of transaction amounts (INR). |  |
| `transactions_per_month` | Transactions per month over the customer's observation window. |  |
| `open_loans` | Loans that are not Closed. |  |
| `loan_outstanding` | Outstanding principal on open loans (INR). |  |
| `products_held` | Open accounts plus open loans. |  |
| `value_score` | 0.7 x percentile rank of total_balance + 0.3 x percentile rank of transactions_per_month (0..1). | accepted_range |
| `value_segment` | Lifetime-value proxy tier: High (score >= 0.8), Medium (>= 0.4), Low. | not_null, accepted_values |

### int_transaction_risk

Rule-based fraud flags and a risk level for every transaction.

| Column | Description | Tests |
|---|---|---|
| `transaction_id` | Primary key. | unique, not_null |
| `account_id` | Account of the transaction. |  |
| `customer_id` | Owner of the account. |  |
| `transaction_type` | Deposit, Withdrawal or Transfer. |  |
| `channel` | ATM, Branch, Online or Mobile. |  |
| `amount` | Transaction amount (INR). |  |
| `transaction_ts` | Transaction timestamp. |  |
| `customer_avg_amount` | Average transaction amount of the customer across all history. |  |
| `amount_to_customer_avg` | amount / customer_avg_amount. |  |
| `flag_amount_spike` | amount > spike_multiple x customer average. |  |
| `flag_very_large` | amount >= very_large_amount. |  |
| `flag_burst` | Part of a window of burst_window_minutes holding >= burst_txn_count transactions on one account. |  |
| `flag_odd_hour` | Transaction between 00:00 and 04:59. |  |
| `flag_count` | Number of flags raised (0-4). | accepted_range |
| `risk_level` | High = 2+ flags or a burst; Medium = one other flag; Low = none. | not_null, accepted_values |

### int_loan_performance

Repayment ratio, overdue bucket and delinquency flag per loan.

| Column | Description | Tests |
|---|---|---|
| `loan_id` | Primary key. | unique, not_null |
| `customer_id` | Borrower. |  |
| `branch_id` | Booking branch. |  |
| `loan_type` | Loan product. |  |
| `principal` | Amount disbursed (INR). |  |
| `tenure_months` | Tenure in months. |  |
| `interest_rate` | Annual interest rate (%). |  |
| `amount_repaid` | Principal repaid (INR). |  |
| `outstanding_principal` | principal - amount_repaid. |  |
| `repayment_ratio` | amount_repaid / principal, between 0 and 1. | accepted_range |
| `days_overdue` | Days overdue. |  |
| `overdue_bucket` | current / 1-30 / 31-90 / 90+. | not_null, accepted_values |
| `delinquency_flag` | True when days_overdue > 0. |  |
| `status` | Loan status. |  |
| `is_defaulted` | True when status = Defaulted. |  |
| `disbursement_date` | Disbursement date. |  |

### int_branch_metrics

Accounts, deposits, transaction volume and loan portfolio per branch.

| Column | Description | Tests |
|---|---|---|
| `branch_id` | Primary key. | unique, not_null |
| `total_accounts` | All accounts held at the branch. |  |
| `active_accounts` | Accounts with status Active. |  |
| `total_deposits` | Sum of balances of non-Closed accounts (INR). |  |
| `transaction_count` | Transactions on the branch's accounts. |  |
| `transaction_value` | Sum of those transaction amounts (INR). |  |
| `open_loans` | Loans booked at the branch that are not Closed. |  |
| `loan_portfolio_size` | Outstanding principal of open loans (INR). |  |
| `delinquent_loans` | Open loans with days_overdue > 0. |  |
| `delinquency_rate` | delinquent_loans / open_loans. | accepted_range |

## Marts (schema MARTS)

### dim_customers

Customer dimension with 360 metrics. One row per customer.

| Column | Description | Tests |
|---|---|---|
| `customer_id` | Primary key. | unique, not_null |
| `customer_name` | Customer name. |  |
| `date_of_birth` | Date of birth. |  |
| `city` | City ('Unknown' if not provided). |  |
| `segment` | Retail / Premium / Business. | not_null, accepted_values |
| `registration_date` | Registration date. |  |
| `total_accounts` | All accounts ever opened. |  |
| `open_accounts` | Accounts not Closed. |  |
| `total_balance` | Sum of balances of non-Closed accounts (INR). |  |
| `average_balance` | Average balance of non-Closed accounts (INR). |  |
| `total_transactions` | Number of transactions. |  |
| `total_transaction_value` | Total transaction value (INR). |  |
| `transactions_per_month` | Average transactions per month. |  |
| `open_loans` | Loans not Closed. |  |
| `loan_outstanding` | Outstanding principal on open loans (INR). |  |
| `products_held` | Open accounts + open loans. |  |
| `value_score` | Lifetime-value proxy score, 0..1. |  |
| `value_segment` | High / Medium / Low. | accepted_values |

### dim_accounts

Account dimension with owner segment and branch details. One row per account.

| Column | Description | Tests |
|---|---|---|
| `account_id` | Primary key. | unique, not_null |
| `customer_id` | Foreign key to dim_customers. | not_null, relationships |
| `branch_id` | Foreign key to dim_branches. | not_null, relationships |
| `account_type` | Savings / Current / Salary / Fixed Deposit. | accepted_values |
| `balance` | Point-in-time balance (INR). |  |
| `open_date` | Date opened. |  |
| `status` | Active / Dormant / Closed. | accepted_values |
| `customer_segment` | Segment of the account owner. |  |
| `branch_name` | Name of the holding branch. |  |
| `branch_city` | City of the holding branch. |  |

### dim_branches

Branch dimension with branch KPIs. One row per branch.

| Column | Description | Tests |
|---|---|---|
| `branch_id` | Primary key. | unique, not_null |
| `branch_name` | Branch name. |  |
| `city` | City. |  |
| `manager` | Current branch manager. |  |
| `opening_date` | Opening date. |  |
| `total_accounts` | Accounts held. |  |
| `active_accounts` | Active accounts. |  |
| `total_deposits` | Sum of non-Closed account balances (INR). |  |
| `transaction_count` | Transaction count. |  |
| `transaction_value` | Transaction value (INR). |  |
| `open_loans` | Open loans. |  |
| `loan_portfolio_size` | Outstanding principal on open loans (INR). |  |
| `delinquent_loans` | Open loans with days overdue > 0. |  |
| `delinquency_rate` | delinquent_loans / open_loans. |  |

### fct_transactions

Transaction fact with fraud flags. One row per transaction.

| Column | Description | Tests |
|---|---|---|
| `transaction_id` | Primary key. | unique, not_null |
| `account_id` | Foreign key to dim_accounts. | not_null, relationships |
| `customer_id` | Foreign key to dim_customers. | not_null, relationships |
| `branch_id` | Branch of the account (denormalised for filtering). | relationships |
| `customer_segment` | Segment of the customer (denormalised for filtering). |  |
| `transaction_type` | Deposit / Withdrawal / Transfer. | accepted_values |
| `channel` | ATM / Branch / Online / Mobile. | accepted_values |
| `amount` | Amount (INR). | accepted_range |
| `transaction_ts` | Timestamp. |  |
| `transaction_date` | Date part of the timestamp. |  |
| `transaction_month` | First day of the transaction month. |  |
| `transaction_hour` | Hour of day (0-23). |  |
| `customer_avg_amount` | Customer's average transaction amount. |  |
| `amount_to_customer_avg` | amount / customer_avg_amount. |  |
| `flag_amount_spike` | Amount far above the customer's average. |  |
| `flag_very_large` | Very large amount. |  |
| `flag_burst` | Part of a burst of transactions. |  |
| `flag_odd_hour` | Odd-hour activity. |  |
| `flag_count` | Number of flags raised. |  |
| `risk_level` | High / Medium / Low. | accepted_values |

### fct_loans

Loan fact with repayment and delinquency metrics. One row per loan.

| Column | Description | Tests |
|---|---|---|
| `loan_id` | Primary key. | unique, not_null |
| `customer_id` | Foreign key to dim_customers. | not_null, relationships |
| `branch_id` | Foreign key to dim_branches. | not_null, relationships |
| `customer_segment` | Segment of the borrower. |  |
| `loan_type` | Loan product. |  |
| `principal` | Amount disbursed (INR). |  |
| `tenure_months` | Tenure in months. |  |
| `interest_rate` | Annual rate (%). |  |
| `amount_repaid` | Principal repaid (INR). |  |
| `outstanding_principal` | Principal still owed (INR). |  |
| `repayment_ratio` | amount_repaid / principal. | accepted_range |
| `days_overdue` | Days overdue. |  |
| `overdue_bucket` | current / 1-30 / 31-90 / 90+. | accepted_values |
| `delinquency_flag` | True when days_overdue > 0. |  |
| `is_defaulted` | True when Defaulted. |  |
| `status` | Active / Closed / Overdue / Defaulted. | accepted_values |
| `disbursement_date` | Disbursement date. |  |

## Snapshots (schema MARTS)

### snap_customers

History of customer segment and city changes (SCD type 2). Current row has dbt_valid_to IS NULL.

Columns: all selected source columns plus `dbt_scd_id`, `dbt_updated_at`, `dbt_valid_from`, `dbt_valid_to`.

### snap_accounts

History of account type and status changes (SCD type 2). Current row has dbt_valid_to IS NULL.

Columns: all selected source columns plus `dbt_scd_id`, `dbt_updated_at`, `dbt_valid_from`, `dbt_valid_to`.

## Custom business-rule tests (`dbt_bank360/tests/`)

| Test | Rule |
|---|---|
| assert_loan_status_matches_days_overdue | Active/Closed = 0 days overdue; Overdue = 1-180; Defaulted > 180 |
| assert_closed_accounts_have_zero_balance | A Closed account has balance 0 |
| assert_no_transaction_before_account_open | Transaction date >= account open date |
| assert_closed_loans_fully_repaid | Closed loan: amount_repaid = principal; no loan repaid above principal |
| assert_high_risk_has_supporting_flags | High risk needs a burst or >= 2 flags; Low risk has no flags |
