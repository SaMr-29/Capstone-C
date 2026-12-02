# Bank360 Data Dictionary

All monetary amounts are in **INR**. Dates are `YYYY-MM-DD`; timestamps are `TIMESTAMP_NTZ` (`YYYY-MM-DD HH:MM:SS`).

---

## 1. RAW Layer (`BANK360.RAW`)

All `RAW_*` tables preserve the incoming CSV schema plus three ingestion metadata columns:
- `source_file` (`VARCHAR`): Stage file path (`METADATA$FILENAME`)
- `file_row_number` (`NUMBER`): Row index inside the CSV (`METADATA$FILE_ROW_NUMBER`)
- `loaded_at` (`TIMESTAMP_NTZ`): Snowflake `COPY INTO` timestamp

| Table | Columns |
|---|---|
| `RAW_CUSTOMERS` | `customer_id`, `name`, `date_of_birth`, `city`, `segment`, `registration_date`, metadata |
| `RAW_BRANCHES` | `branch_id`, `name`, `city`, `manager`, `opening_date`, metadata |
| `RAW_ACCOUNTS` | `account_id`, `customer_id`, `branch_id`, `account_type`, `balance`, `open_date`, `status`, metadata |
| `RAW_TRANSACTIONS` | `transaction_id`, `account_id`, `type`, `amount`, `timestamp`, `channel`, metadata |
| `RAW_LOANS` | `loan_id`, `customer_id`, `branch_id`, `loan_type`, `principal`, `tenure_months`, `interest_rate`, `amount_repaid`, `days_overdue`, `status`, `disbursement_date`, metadata |
| `AUDIT_LOG` | `audit_id`, `batch_folder`, `table_name`, `file_name`, `rows_loaded`, `rows_rejected`, `status`, `error_message`, `load_time` |

---

## 2. STAGING Layer (`BANK360.STAGING`)

Standardization applied in `stg_*` views:
- Deduplication per primary key keeping latest `(loaded_at DESC, source_file DESC, file_row_number DESC)`
- Whitespace trimming and canonical casing (`Retail`/`Premium`/`Business`, `Savings`/`Current`/`Salary`/`Fixed Deposit`, `Active`/`Dormant`/`Closed`, `Deposit`/`Withdrawal`/`Transfer`, `ATM`/`Branch`/`Online`/`Mobile`, `Home`/`Personal`/`Auto`/`Education`/`Business`, `Active`/`Closed`/`Overdue`/`Defaulted`)
- `NULL` customer cities mapped to `'Unknown'`

---

## 3. INTERMEDIATE Layer (`BANK360.INTERMEDIATE`)

### `int_customer_value`
| Column | Description |
|---|---|
| `customer_id` | Customer primary key |
| `total_balance` | Sum of balances across all customer accounts |
| `avg_balance` | Average balance across customer accounts |
| `transactions_per_month` | Total transactions divided by active months since registration/first txn |
| `num_products_held` | Count of non-closed accounts plus open loans |
| `value_segment` | CLV proxy (`High Value`, `Medium Value`, `Standard`, `Inactive`) |

### `int_transaction_risk`
| Column | Description |
|---|---|
| `transaction_id` | Transaction primary key |
| `customer_avg_amount` | Customer's historical average transaction amount |
| `is_amount_spike` | `TRUE` when `amount > 10 * customer_avg_amount` |
| `is_very_large_amount` | `TRUE` when `amount >= 500,000` INR |
| `is_burst_activity` | `TRUE` when `>= 5` transactions occur on the same `account_id` within 10 minutes |
| `is_odd_hour` | `TRUE` when transaction hour is `00:00–04:59` |
| `fraud_flag_count` | Count of triggered flags (`0..4`) |
| `risk_level` | `High` (`>= 2` flags), `Medium` (`1` flag), `Low` (`0` flags) |
| `risk_reasons` | Comma-separated list of triggered rule identifiers |

### `int_loan_performance`
| Column | Description |
|---|---|
| `loan_id` | Loan primary key |
| `repayment_ratio` | `amount_repaid / principal` (`0.0000` to `1.0000`) |
| `outstanding_principal` | `GREATEST(principal - amount_repaid, 0)` |
| `overdue_bucket` | `Current` (`0`), `1-30 Days`, `31-90 Days`, `90+ Days` (`> 90`) |
| `is_delinquent` | `TRUE` when `days_overdue > 0` |

### `int_branch_metrics`
| Column | Description |
|---|---|
| `branch_id` | Branch primary key |
| `total_accounts` / `active_accounts` | Account counts assigned to branch |
| `total_deposits_balance` | Sum of account balances at branch |
| `transaction_volume` / `transaction_value` | Total count and INR value of transactions on branch accounts |
| `loan_portfolio_principal` | Sum of loan principal originated at branch |
| `delinquency_rate` | `delinquent_loans / total_loans` |

---

## 4. MARTS Layer (`BANK360.MARTS`)

| Table | Type | Key Columns |
|---|---|---|
| `dim_customers` | Dimension | `customer_sk`, `customer_id`, demographics, `total_balance`, `avg_balance`, `transactions_per_month`, `num_products_held`, `value_segment` |
| `dim_accounts` | Dimension | `account_sk`, `account_id`, `customer_id`, `branch_id`, `account_type`, `balance`, `status`, txn summaries |
| `dim_branches` | Dimension | `branch_sk`, `branch_id`, `branch_name`, `city`, `manager_name`, `total_deposits_balance`, `transaction_volume`, `loan_portfolio_principal`, `delinquency_rate` |
| `fct_transactions` | Fact | `transaction_sk`, `transaction_id`, `account_id`, `customer_id`, `branch_id`, `transaction_type`, `channel`, `amount`, `transaction_timestamp`, fraud flags & `risk_level` |
| `fct_loans` | Fact | `loan_sk`, `loan_id`, `customer_id`, `branch_id`, `loan_type`, `principal`, `amount_repaid`, `outstanding_principal`, `repayment_ratio`, `days_overdue`, `overdue_bucket`, `is_delinquent`, `status` |

---

## 5. SNAPSHOTS Layer (`BANK360.SNAPSHOTS`)

| Table | Source | Tracked Columns (`check`) |
|---|---|---|
| `snap_customers` | `stg_customers` | `segment`, `city` |
| `snap_accounts` | `stg_accounts` | `account_type`, `status` |
