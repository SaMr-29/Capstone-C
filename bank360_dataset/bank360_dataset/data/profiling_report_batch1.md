# Bank360 profiling report - batch 1

## 1. File profile - batch 1 (raw, as delivered)

### customers: 5,025 rows x 6 cols
- exact duplicate rows: 25; duplicate customer_id values: 25
- nulls: {'city': np.int64(18)}
- `city` distinct raw values (12): 'Bengaluru':838, 'Mumbai':810, 'Delhi':719, 'Chennai':627, 'Hyderabad':534, 'Pune':383, 'Kolkata':354, 'Ahmedabad':231, 'Kochi':194, 'Lucknow':169, 'Jaipur':148, nan:18
- `segment` distinct raw values (14): 'Retail':3727, 'Premium':678, 'Business':476, 'RETAIL':30, 'retail':29, 'Retail ':27, ' Retail':22, 'Premium ':8, 'Business ':6, ' Business':6, ' Premium':6, 'premium':5, 'BUSINESS':4, 'PREMIUM':1

### accounts: 8,169 rows x 7 cols
- exact duplicate rows: 24; duplicate account_id values: 24
- nulls: none
- `branch_id` distinct raw values (25): 'BR009':413, 'BR010':391, 'BR022':377, 'BR002':374, 'BR014':364, 'BR012':362, 'BR011':361, 'BR013':359, 'BR001':359, 'BR008':354, 'BR019':334, 'BR007':331, 'BR005':328, 'BR024':327
- `account_type` distinct raw values (19): 'Savings':5277, 'Current':1163, 'Fixed Deposit':981, 'Salary':657, 'savings':19, ' Savings':19, 'SAVINGS':15, 'Savings ':13, 'CURRENT':5, 'Current ':4, 'current':3, 'SALARY':2, ' Current':2, 'salary':2
- `status` distinct raw values (15): 'Active':6958, 'Dormant':574, 'Closed':481, 'Active ':37, 'active':32, ' Active':32, 'ACTIVE':30, 'DORMANT':6, 'Closed ':5, 'closed':4, 'Dormant ':3, ' Closed':2, ' Dormant':2, 'dormant':2
- `balance` range: min 0.00 | p50 44,252.43 | p95 1,847,751.99 | p99.9 12,852,699.79 | max 47,755,718.58

### transactions: 262,895 rows x 6 cols
- exact duplicate rows: 393; duplicate transaction_id values: 393
- nulls: none
- `type` distinct raw values (15): 'Withdrawal':94571, 'Transfer':89524, 'Deposit':76157, 'WITHDRAWAL':246, 'Withdrawal ':245, 'withdrawal':240, 'Transfer ':235, 'TRANSFER':233, 'transfer':231, ' Withdrawal':229, ' Transfer':210, 'Deposit ':201, 'DEPOSIT':193, 'deposit':190
- `channel` distinct raw values (19): 'Mobile':91446, 'Online':67068, 'ATM':63947, 'Branch':38063, 'mobile':229, 'Mobile ':217, ' Mobile':215, 'MOBILE':212, 'Online ':171, 'ONLINE':169, 'atm':169, 'online':166, 'ATM ':159, ' Online':153
- `amount` range: min 41.67 | p50 6,000.00 | p95 65,081.60 | p99.9 758,498.35 | max 5,000,000.00

### loans: 1,045 rows x 11 cols
- exact duplicate rows: 4; duplicate loan_id values: 4
- nulls: none
- `branch_id` distinct raw values (25): 'BR008':55, 'BR001':54, 'BR009':52, 'BR014':52, 'BR013':50, 'BR022':48, 'BR024':48, 'BR010':46, 'BR007':46, 'BR015':45, 'BR012':45, 'BR021':45, 'BR002':45, 'BR019':42
- `loan_type` distinct raw values (12): 'Home':279, 'Personal':265, 'Auto':191, 'Education':154, 'Business':147, 'Auto ':2, 'business':2, ' Education':1, 'home':1, 'Business ':1, 'auto':1, 'AUTO':1
- `tenure_months` distinct raw values (13): '60':200, '36':154, '48':98, '240':91, '84':89, '24':86, '120':76, '300':62, '180':50, '360':47, '96':38, '72':28, '12':26
- `status` distinct raw values (13): 'Active':773, 'Closed':109, 'Overdue':108, 'Defaulted':36, 'ACTIVE':5, 'Active ':5, 'active':3, 'Defaulted ':1, 'Overdue ':1, ' Active':1, 'overdue':1, ' Closed':1, 'closed':1
- `principal` range: min 50,000.00 | p50 970,000.00 | p95 7,242,000.00 | p99.9 32,554,440.00 | max 36,790,000.00
- `tenure_months` range: min 12.00 | p50 60.00 | p95 300.00 | p99.9 360.00 | max 360.00
- `interest_rate` range: min 7.50 | p50 9.85 | p95 14.75 | p99.9 17.79 | max 17.95
- `amount_repaid` range: min 2,018.70 | p50 157,798.78 | p95 1,629,060.93 | p99.9 12,116,401.80 | max 16,154,538.81
- `days_overdue` range: min 0.00 | p50 0.00 | p95 89.40 | p99.9 676.08 | max 699.00

### branches: 25 rows x 5 cols
- exact duplicate rows: 0; duplicate branch_id values: 0
- nulls: none
- `city` distinct raw values (11): 'Bengaluru':4, 'Mumbai':4, 'Delhi':3, 'Chennai':3, 'Hyderabad':3, 'Pune':2, 'Kolkata':2, 'Ahmedabad':1, 'Jaipur':1, 'Kochi':1, 'Lucknow':1
- `opening_date` distinct raw values (25): '2006-10-24':1, '2013-03-09':1, '2022-04-30':1, '2013-09-20':1, '2013-04-09':1, '2004-06-02':1, '2017-02-21':1, '2004-07-08':1, '2005-11-29':1, '2014-08-04':1, '2012-03-19':1, '2009-10-16':1, '2008-10-11':1, '2018-03-09':1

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
- PASS - Dormant accounts have no txns in last 180 days

## 3. Distribution checks

Customers by segment: {'Retail': 0.763, 'Premium': 0.139, 'Business': 0.098}
Customers by city: {'Bengaluru': 0.167, 'Mumbai': 0.162, 'Delhi': 0.143, 'Chennai': 0.125, 'Hyderabad': 0.107, 'Pune': 0.076, 'Kolkata': 0.071, 'Ahmedabad': 0.046, 'Kochi': 0.039, 'Lucknow': 0.034, 'Jaipur': 0.03}
Accounts by status: {'Active': 0.867, 'Dormant': 0.072, 'Closed': 0.061}
Accounts by type: {'Savings': 0.654, 'Current': 0.144, 'Fixed Deposit': 0.121, 'Salary': 0.081}

Balance by segment (non-closed):
```
               50%        95%         max
segment                                  
Business  625952.0  5630241.0  47755719.0
Premium   436264.0  2790332.0  13487425.0
Retail     24800.0   185716.0   1206080.0
```

Transaction amount percentiles (INR): p50 6,000 | p90 36,903 | p99 190,588 | p99.9 759,772 | max 5,000,000
Share of txns >= 500,000: 0.1825% (479 rows)
Txns per transacting account per month by segment: {'Business': 8.96, 'Premium': 3.33, 'Retail': 1.88}

Type x channel (row %):
```
channel      ATM  Branch  Mobile  Online
type                                    
Deposit     21.9    30.2    30.0    17.9
Transfer     0.0     4.0    50.2    45.7
Withdrawal  49.8    12.1    24.9    13.2
```

Monthly volume / value:
```
           count          sum
timestamp                    
2025-01    19298  339231037.0
2025-02    16591  297544159.0
2025-03    20317  360599356.0
2025-04    20444  372171202.0
2025-05    20764  395376076.0
2025-06    19023  340280538.0
2025-07    21542  387691427.0
2025-08    21090  394785498.0
2025-09    22485  412884219.0
2025-10    26034  478226818.0
2025-11    25590  479325888.0
2025-12    29324  549548222.0
```

Odd-hour share (00:00-04:59): 1.59%

Reference fraud rules (spike > 10x customer avg, amount >= 500,000, 00-04h, >= 5 txns / 10 min):
Flag rates: f_spike=0.591%, f_large=0.182%, f_odd=1.593%, f_burst=0.303%; any flag=2.324%
Flags per txn: {0: 256401, 1: 5273, 2: 750, 3: 78}

Injected fraud vs reference rules (recall):
```
                     rows  detected
fraud_pattern                      
amount_spike          391      0.89
burst                 795      1.00
odd_hour              313      1.00
odd_hour_very_large    78      1.00
very_large_amount     130      1.00
```
- PASS - Reference rules detect >= 95% of injected fraud (97.5%)
- PASS - Injected fraud is 0.2%-1.5% of transactions (0.65%)

Loans by status: {'Active': 0.753, 'Closed': 0.107, 'Overdue': 0.106, 'Defaulted': 0.035}
Loans by type: {'Home': 278, 'Personal': 265, 'Auto': 195, 'Education': 155, 'Business': 148}
Overdue buckets (all loans): {'current': 895, '90+': 51, '1-30': 48, '31-90': 47}
Delinquency rate (days_overdue > 0): 14.02%; repayment ratio (amount_repaid/principal) mean: 0.320
- PASS - Most loans are current or closed (>= 75%)
- PASS - Defaulted loans are a small share (1%-8%)
- PASS - Every overdue bucket is populated
Accounts per customer: mean 1.63, max 4

## Result
ALL HARD CHECKS PASSED