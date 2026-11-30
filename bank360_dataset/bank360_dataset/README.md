# Bank360 – synthetic dataset (deliverable 1)

All data is synthetic (seeded NumPy generator). No real customer data. Currency: INR.
Generated with `--seed 360`; the same seed and batch order reproduces byte-identical files (verified by checksum).

## Run

```bash
pip install pandas numpy
python generate_bank360.py --batch 1        # initial load: 2025-01-01 .. 2025-12-31
python generate_bank360.py --batch 2        # refresh batch: 2026-01 (reads data/_state)
python profile_bank360.py --batch 1         # profiling + validation -> data/profiling_report_batch1.md
python profile_bank360.py --batch 2
# options: --customers N (default 5000), --seed N, --out DIR, --no-dirt
```

Batches must be run in order. `--batch 3`, `4`, ... produce further monthly refreshes the same way.

## What is in `data/`

| Path | Purpose |
|---|---|
| `batch1/*_batch1.csv`, `batch2/*_batch2.csv` | **Files to load into Snowflake RAW** (5 entities per batch) |
| `profiling_report_batchN.md` | Pre-load profile: row counts, nulls, duplicates, ranges, integrity and distribution checks |
| `_ground_truth/` | **Do not load.** Injected fraud labels, change log for snapshot verification, data-quality manifest |
| `_state/` | **Do not load.** Clean state the generator needs to build the next batch |

### Volumes

| Entity | Batch 1 | Batch 2 (delta) |
|---|---|---|
| customers | 5,025 rows (5,000 unique + 25 duplicates) | 226 (126 new + 100 changed) |
| accounts | 8,169 (8,145 unique + 24 dup) | 393 (270 new + 123 changed) |
| transactions | 262,895 (incl. 393 dup) | 24,230 |
| loans | 1,045 (1,041 unique + 4 dup) | 969 (36 new + 933 updated) |
| branches | 25 | 3 (1 new + 2 manager changes) |

## Data dictionary

**customers**: `customer_id` (PK, `CUST000001`), `name`, `date_of_birth`, `city`, `segment` (Retail / Premium / Business), `registration_date`

**accounts**: `account_id` (PK, `ACC00000001`), `customer_id` (FK), `branch_id` (FK), `account_type` (Savings / Current / Salary / Fixed Deposit), `balance`, `open_date`, `status` (Active / Dormant / Closed)

**transactions**: `transaction_id` (PK, `TXN00000001`), `account_id` (FK), `type` (Deposit / Withdrawal / Transfer), `amount`, `timestamp` (`YYYY-MM-DD HH:MM:SS`, no timezone), `channel` (ATM / Branch / Online / Mobile)

**loans**: `loan_id` (PK, `LN000001`), `customer_id` (FK), `branch_id` (FK), `loan_type` (Home / Personal / Auto / Education / Business), `principal`, `tenure_months`, `interest_rate` (% p.a.), `amount_repaid`, `days_overdue`, `status` (Active / Closed / Overdue / Defaulted), `disbursement_date`

**branches**: `branch_id` (PK, `BR001`), `name`, `city`, `manager`, `opening_date`

Relationships: customers 1—N accounts, customers 1—N loans, accounts 1—N transactions, branches 1—N accounts, branches 1—N loans.

## Design decisions you should know about

1. **One column beyond the brief:** `loans.disbursement_date`. Without it, repayment progress and overdue age cannot be made consistent.
2. **`amount_repaid` is principal repaid** (from the amortisation schedule), not total cash paid. So `amount_repaid / principal` is a 0–1 repayment ratio; Closed loans are exactly 1.0.
3. **Loan status is derivable from `days_overdue`**: Closed = fully repaid, 0 days; Active = 0 days; Overdue = 1–180 days; Defaulted = more than 180 days. Overdue buckets for `int_loan_performance`: current / 1–30 / 31–90 / 90+ (90+ includes Defaulted).
4. **Balances are point-in-time values, not reconciled** to the transaction history (no running-balance logic).
5. **Dormant accounts** have no transactions in the last 180 days (checked). Closed accounts have balance 0 and no activity after closure. Fixed Deposit accounts rarely transact.
6. **Closed loans are ~11% of loans, not higher**, because a loan can only be fully repaid if the customer has been around longer than its tenure.
7. **Batch 2 files are deltas**: new rows plus rows whose values changed. Unchanged customers/accounts are not repeated; open loans are all repeated because repayments change them. Balances change only on delivered account rows.

## Realism built in (measured on batch 1, see profiling report)

- Transaction amounts: lognormal by segment, median ₹1,800 (Retail) / ₹7,000 (Premium) / ₹15,000 (Business); ATM capped at ₹25,000 in multiples of 100; p99.9 ≈ ₹7.6 lakh, max ₹50 lakh; 0.18% of transactions ≥ ₹5 lakh.
- Frequency by segment: ~1.9 / 3.3 / 9.0 transactions per transacting account per month (Retail / Premium / Business). Seasonal lift in Oct–Dec, weekend dip, month-start/end bump, hour-of-day profile per channel.
- Accounts: 86.7% Active, 7.2% Dormant, 6.1% Closed. Balances differ by segment and type.
- Loans: ~75% Active and current, ~11% Closed, ~11% Overdue, ~3.5% Defaulted. Rates and tenures vary by loan type.

## Fraud patterns (for `int_transaction_risk`)

About 0.65% of batch-1 transactions are injected suspicious patterns, labelled in `_ground_truth/injected_fraud_batchN.csv` (not in the loadable files):

| Pattern | Injected how |
|---|---|
| `amount_spike` | 25–80× the segment's normal amount (capped at ₹4.5 lakh) |
| `very_large_amount` | ₹5.5 lakh – ₹25 lakh, daytime |
| `odd_hour` | 00:00–04:59, 3–12× normal amount |
| `odd_hour_very_large` | both of the above |
| `burst` | 6–14 transactions on one account inside <10 minutes |

Reference rules used in `profile_bank360.py` (use or tune them in dbt): amount > 10× the customer's all-history average; amount ≥ 500,000; hour < 5; ≥ 5 transactions on an account within 10 minutes. These detect 97.5% (batch 1) and 95.0% (batch 2) of injected rows. `amount_spike` recall is only 81–89% because Business spikes are capped at ₹4.5 lakh, which sometimes falls below 10× a Business customer's average. Natural data also trips the rules (e.g. ~1.6% odd-hour), so a risk level that needs ≥ 2 flags for High is more sensible than any single flag.

## Deliberate RAW data-quality issues (so STAGING has real work)

Injected into every batch (counts in `_ground_truth/data_quality_manifest_batchN.json`; use `--no-dirt` to turn off):

- exact duplicate rows (all entities except branches): same primary key, identical content
- inconsistent casing / leading-trailing whitespace in `segment`, `status`, `account_type`, `loan_type`, `type`, `channel`, and some names
- ~0.4% of customers have NULL `city`

Cleaning rule: `UPPER/TRIM` then map to the canonical values above; dedupe on the primary key keeping the **latest file** (use `METADATA$FILENAME` and `METADATA$FILE_ROW_NUMBER` in RAW so "latest" is defined). Empty CSV fields should load as NULL (`NULL_IF = ('')`, `EMPTY_FIELD_AS_NULL = TRUE`).

## Refresh simulation (batch 2) – what changed

Listed in `_ground_truth/change_log_batch2.csv` (390 changes) so you can prove the snapshots caught them:

- **Customers:** 60 segment changes, 40 city changes (snapshot `snap_customers`)
- **Accounts:** 113 status changes (Active→Dormant 37, Active→Closed 18, Dormant→Active 47, Dormant→Closed 11) and 9 type changes (snapshot `snap_accounts`)
- **Loans:** repayments applied to every open loan; 166 status/overdue-day movements (cures, new delinquencies, roll-forwards, defaults) plus 36 new loans
- **Branches:** 2 manager changes, 1 new branch
- **Transactions:** 24,230 new transactions for January 2026, IDs continuing from batch 1 (141 injected fraud rows)

Customers and accounts keep the same IDs, so a snapshot on `stg_customers` (check columns `segment`, `city`) and `stg_accounts` (`account_type`, `status`) will show new versions.

## Loading into Snowflake (suggested)

```sql
CREATE FILE FORMAT FF_CSV TYPE=CSV SKIP_HEADER=1 FIELD_OPTIONALLY_ENCLOSED_BY='"' NULL_IF=('') EMPTY_FIELD_AS_NULL=TRUE;
-- PUT file://.../batch1/*.csv @STG_BANK360/batch1/;   then COPY INTO RAW.<table> ... FROM @STG_BANK360/batch1/ PATTERN='.*customers.*'
-- Keep batch1/ and batch2/ as separate stage folders; the batch 2 load is the "new files arrive" event for SP_ and TSK_ objects.
```

Dates are `YYYY-MM-DD`, timestamps `YYYY-MM-DD HH:MM:SS`; load them as `DATE` / `TIMESTAMP_NTZ`.
