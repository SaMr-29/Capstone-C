# Bank360 profiling report - batch 2

## 1. File profile - batch 2 (raw, as delivered)

### customers: 226 rows x 6 cols
- exact duplicate rows: 1; duplicate customer_id values: 1
- nulls: {'city': np.int64(1)}
- `city` distinct raw values (12): 'Mumbai':47, 'Bengaluru':40, 'Delhi':24, 'Pune':22, 'Hyderabad':22, 'Chennai':20, 'Kolkata':12, 'Ahmedabad':10, 'Jaipur':10, 'Kochi':10, 'Lucknow':8, nan:1
- `segment` distinct raw values (7): 'Retail':134, 'Premium':63, 'Business':21, 'RETAIL':3, 'premium':2, 'Premium ':2, ' Premium':1

### accounts: 393 rows x 7 cols
- exact duplicate rows: 1; duplicate account_id values: 1
- nulls: none
- `branch_id` distinct raw values (26): 'BR003':25, 'BR011':21, 'BR013':21, 'BR008':20, 'BR001':20, 'BR007':20, 'BR005':20, 'BR016':20, 'BR019':19, 'BR010':17, 'BR006':17, 'BR022':16, 'BR009':16, 'BR002':15
- `account_type` distinct raw values (8): 'Savings':233, 'Current':64, 'Fixed Deposit':48, 'Salary':43, ' Savings':2, 'SAVINGS':1, 'savings':1, 'Current ':1
- `status` distinct raw values (9): 'Active':322, 'Dormant':35, 'Closed':29, 'Active ':2, 'ACTIVE':1, ' Active':1, 'active':1, 'dormant':1, 'Dormant ':1
- `balance` range: min 0.00 | p50 39,577.55 | p95 1,660,482.54 | p99.9 6,521,562.38 | max 6,933,119.10

### transactions: 24,230 rows x 6 cols
- exact duplicate rows: 36; duplicate transaction_id values: 36
- nulls: none
- `type` distinct raw values (15): 'Withdrawal':8674, 'Transfer':8336, 'Deposit':6959, 'WITHDRAWAL':30, 'withdrawal':30, ' Withdrawal':27, 'deposit':24, 'DEPOSIT':23, 'Withdrawal ':23, 'Transfer ':23, 'transfer':21, ' Transfer':20, 'TRANSFER':19, 'Deposit ':14
- `channel` distinct raw values (19): 'Mobile':8441, 'Online':6278, 'ATM':5881, 'Branch':3406, 'MOBILE':26, 'mobile':24, 'ATM ':21, ' Mobile':19, 'ONLINE':18, 'Online ':17, 'atm':16, ' Online':16, ' ATM':12, 'BRANCH':10
- `amount` range: min 100.00 | p50 6,137.46 | p95 64,918.45 | p99.9 721,848.29 | max 2,192,657.31

### loans: 969 rows x 11 cols
- exact duplicate rows: 3; duplicate loan_id values: 3
- nulls: none
- `branch_id` distinct raw values (25): 'BR008':53, 'BR009':52, 'BR001':49, 'BR014':49, 'BR010':45, 'BR013':45, 'BR024':45, 'BR022':44, 'BR021':44, 'BR012':41, 'BR002':41, 'BR015':40, 'BR007':40, 'BR011':38
- `loan_type` distinct raw values (11): 'Home':287, 'Personal':214, 'Auto':178, 'Education':153, 'Business':128, 'HOME':3, 'Personal ':2, ' Business':1, ' Education':1, 'Home ':1, 'PERSONAL':1
- `tenure_months` distinct raw values (13): '60':187, '36':122, '240':94, '48':88, '84':82, '120':78, '24':69, '300':65, '180':53, '360':48, '96':40, '72':27, '12':16
- `status` distinct raw values (10): 'Active':822, 'Overdue':89, 'Defaulted':36, 'Active ':6, ' Active':5, 'active':3, 'Closed':3, 'ACTIVE':3, 'Defaulted ':1, ' Defaulted':1
- `principal` range: min 50,000.00 | p50 1,020,000.00 | p95 7,306,000.00 | p99.9 32,753,440.00 | max 36,790,000.00
- `tenure_months` range: min 12.00 | p50 72.00 | p95 300.00 | p99.9 360.00 | max 360.00
- `interest_rate` range: min 7.50 | p50 9.60 | p95 14.66 | p99.9 17.80 | max 17.95
- `amount_repaid` range: min 0.00 | p50 129,892.31 | p95 1,327,345.87 | p99.9 13,199,116.02 | max 16,692,755.99
- `days_overdue` range: min 0.00 | p50 0.00 | p95 116.60 | p99.9 708.70 | max 730.00

### branches: 3 rows x 5 cols
- exact duplicate rows: 0; duplicate branch_id values: 0
- nulls: none
- `city` distinct raw values (2): 'Bengaluru':2, 'Chennai':1
- `opening_date` distinct raw values (3): '2008-10-11':1, '2013-03-09':1, '2026-01-01':1

## 2. Integrity checks (cleaned, deduplicated, all batches up to this one)
- PASS - accounts.customer_id -> customers
- PASS - accounts.branch_id -> branches
- PASS - transactions.account_id -> accounts
- PASS - loans.customer_id -> customers
- PASS - loans.branch_id -> branches
- PASS - all categorical values map to canonical set
- PASS - account open_date >= customer registration_date
- PASS - customer age at registration >= 18
- PASS - no transaction before account open_date
- PASS - amounts > 0, balances >= 0
- PASS - ATM transactions are never Transfers
- PASS - ATM amounts <= 25,000
- PASS - Closed accounts have balance 0
- PASS - loan disbursement_date >= customer registration_date
- PASS - 0 <= amount_repaid <= principal
- PASS - Closed loans: fully repaid and 0 days overdue
- PASS - Status rule: Active/Closed => 0 days; Overdue => 1..180; Defaulted => >180

## 3. Distribution checks

Customers by segment: {'Retail': 0.755, 'Premium': 0.146, 'Business': 0.099}
Customers by city: {'Bengaluru': 0.167, 'Mumbai': 0.163, 'Delhi': 0.142, 'Chennai': 0.123, 'Hyderabad': 0.106, 'Pune': 0.078, 'Kolkata': 0.071, 'Ahmedabad': 0.046, 'Kochi': 0.039, 'Lucknow': 0.034, 'Jaipur': 0.03}
Accounts by status: {'Active': 0.871, 'Dormant': 0.067, 'Closed': 0.062}
Accounts by type: {'Savings': 0.65, 'Current': 0.145, 'Fixed Deposit': 0.122, 'Salary': 0.083}

Balance by segment (non-closed):
```
               50%        95%         max
segment                                  
Business  626727.0  5567624.0  47755719.0
Premium   411670.0  2778068.0  13487425.0
Retail     25139.0   194202.0   2655555.0
```

Transaction amount percentiles (INR): p50 6,155 | p90 37,100 | p99 186,906 | p99.9 722,420 | max 2,192,657
Share of txns >= 500,000: 0.1777% (43 rows)
Txns per transacting account per month by segment: {'Business': 12.04, 'Premium': 4.79, 'Retail': 2.88}

Type x channel (row %):
```
channel      ATM  Branch  Mobile  Online
type                                    
Deposit     22.2    29.7    29.8    18.3
Transfer     0.0     4.0    49.9    46.1
Withdrawal  49.7    11.6    25.4    13.4
```

Monthly volume / value:
```
           count          sum
timestamp                    
2026-01    24194  438530101.0
```

Odd-hour share (00:00-04:59): 1.58%

Reference fraud rules (spike > 10x customer avg, amount >= 500,000, 00-04h, >= 5 txns / 10 min):
Flag rates: f_spike=0.591%, f_large=0.178%, f_odd=1.583%, f_burst=0.236%; any flag=2.248%
Flags per txn: {0: 23650, 1: 469, 2: 68, 3: 7}

Injected fraud vs reference rules (recall):
```
                     rows  detected
fraud_pattern                      
amount_spike           36     0.806
burst                  57     1.000
odd_hour               29     1.000
odd_hour_very_large     7     1.000
very_large_amount      12     1.000
```
- PASS - Reference rules detect >= 95% of injected fraud (95.0%)
- PASS - Injected fraud is 0.2%-1.5% of transactions (0.58%)

Loans by status: {'Active': 0.776, 'Closed': 0.106, 'Overdue': 0.083, 'Defaulted': 0.035}
Loans by type: {'Home': 289, 'Personal': 276, 'Auto': 198, 'Education': 162, 'Business': 152}
Overdue buckets (all loans): {'current': 950, '90+': 57, '31-90': 51, '1-30': 19}
Delinquency rate (days_overdue > 0): 11.79%; repayment ratio (amount_repaid/principal) mean: 0.323
- PASS - Most loans are current or closed (>= 75%)
- PASS - Defaulted loans are a small share (1%-8%)
- PASS - Every overdue bucket is populated
Accounts per customer: mean 1.64, max 5

## Result
ALL HARD CHECKS PASSED