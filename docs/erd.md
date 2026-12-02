# Bank360 Entity-Relationship Diagram (ERD)

## Conceptual & Logical ERD

```mermaid
erDiagram
    CUSTOMERS ||--o{ ACCOUNTS : "owns (1:N)"
    CUSTOMERS ||--o{ LOANS : "borrows (1:N)"
    BRANCHES ||--o{ ACCOUNTS : "manages (1:N)"
    BRANCHES ||--o{ LOANS : "originates (1:N)"
    ACCOUNTS ||--o{ TRANSACTIONS : "records (1:N)"

    CUSTOMERS {
        varchar customer_id PK "CUST000001"
        varchar name
        date date_of_birth
        varchar city "Nullable in RAW; Unknown in STAGING"
        varchar segment "Retail | Premium | Business"
        date registration_date
    }

    BRANCHES {
        varchar branch_id PK "BR001"
        varchar name
        varchar city
        varchar manager
        date opening_date
    }

    ACCOUNTS {
        varchar account_id PK "ACC00000001"
        varchar customer_id FK "-> CUSTOMERS.customer_id"
        varchar branch_id FK "-> BRANCHES.branch_id"
        varchar account_type "Savings | Current | Salary | Fixed Deposit"
        number balance "INR, >= 0"
        date open_date
        varchar status "Active | Dormant | Closed"
    }

    TRANSACTIONS {
        varchar transaction_id PK "TXN00000001"
        varchar account_id FK "-> ACCOUNTS.account_id"
        varchar type "Deposit | Withdrawal | Transfer"
        number amount "INR, > 0"
        timestamp_ntz timestamp
        varchar channel "ATM | Branch | Online | Mobile"
    }

    LOANS {
        varchar loan_id PK "LN000001"
        varchar customer_id FK "-> CUSTOMERS.customer_id"
        varchar branch_id FK "-> BRANCHES.branch_id"
        varchar loan_type "Home | Personal | Auto | Education | Business"
        number principal "INR, > 0"
        number tenure_months
        number interest_rate "% p.a."
        number amount_repaid "Principal repaid (INR)"
        number days_overdue
        varchar status "Active | Closed | Overdue | Defaulted"
        date disbursement_date
    }
```

## Primary & Foreign Keys Summary

| Entity | Primary Key | Foreign Keys | Grain |
|---|---|---|---|
| `CUSTOMERS` | `customer_id` | — | 1 row per unique customer |
| `BRANCHES` | `branch_id` | — | 1 row per bank branch |
| `ACCOUNTS` | `account_id` | `customer_id -> CUSTOMERS`, `branch_id -> BRANCHES` | 1 row per bank account |
| `TRANSACTIONS` | `transaction_id` | `account_id -> ACCOUNTS` | 1 row per transaction event |
| `LOANS` | `loan_id` | `customer_id -> CUSTOMERS`, `branch_id -> BRANCHES` | 1 row per loan contract |

## Warehouse Star Schema (`BANK360.MARTS`)

- **Dimensions**: `dim_customers`, `dim_accounts`, `dim_branches`
- **Facts**: `fct_transactions` (links to `dim_accounts`, `dim_customers`, `dim_branches`), `fct_loans` (links to `dim_customers`, `dim_branches`)
- **SCD Type 2 Snapshots (`BANK360.SNAPSHOTS`)**: `snap_customers` (`segment`, `city`), `snap_accounts` (`account_type`, `status`)
