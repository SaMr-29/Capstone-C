#!/usr/bin/env python3
"""
Bank360 synthetic data generator (repeatable, seeded, batch-aware).

Usage
-----
    python generate_bank360.py --batch 1          # initial load  (2025-01-01 .. 2025-12-31)
    python generate_bank360.py --batch 2          # refresh batch (next calendar month, 2026-01)
    python generate_bank360.py --batch 3          # optional further refreshes (one month each)

Options
    --out DIR            output folder (default: data)
    --seed N             base seed (default: 360). Same seed + same batch order = identical files
    --customers N        customers in batch 1 (default: 5000)
    --no-dirt            skip the controlled data-quality issues injected into RAW files

Outputs (in DIR)
    batchN/<entity>_batchN.csv       files to load into Snowflake RAW
    _ground_truth/                   NOT for loading: injected fraud labels, change log, DQ manifest
    _state/                          generator state needed to produce the next batch (NOT for loading)

All data is synthetic. Currency is INR. No real customer data is used.
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
import pandas as pd

# ----------------------------------------------------------------------------------------------
# Reference data / parameters
# ----------------------------------------------------------------------------------------------
SEGMENTS = ["Retail", "Premium", "Business"]
SEG_P = [0.76, 0.14, 0.10]

CITY_BRANCHES = {"Bengaluru": 4, "Mumbai": 4, "Delhi": 3, "Chennai": 3, "Hyderabad": 3, "Pune": 2,
                 "Kolkata": 2, "Ahmedabad": 1, "Jaipur": 1, "Kochi": 1, "Lucknow": 1}
CITIES = list(CITY_BRANCHES)
CITY_P = [0.17, 0.17, 0.14, 0.12, 0.11, 0.08, 0.07, 0.04, 0.03, 0.04, 0.03]
AREAS = ["Central", "North", "South", "East", "West", "Main Road", "Tech Park", "Market Street",
         "Station Road", "Business District"]

FIRST = ["Aarav", "Vivaan", "Aditya", "Arjun", "Sai", "Reyansh", "Krishna", "Ishaan", "Rohan", "Karthik",
         "Rahul", "Amit", "Vikram", "Suresh", "Ramesh", "Manoj", "Pranav", "Nikhil", "Harish", "Varun",
         "Ananya", "Diya", "Aadhya", "Saanvi", "Priya", "Kavya", "Meera", "Neha", "Pooja", "Divya",
         "Lakshmi", "Sneha", "Ritu", "Anjali", "Deepa", "Shruti", "Swathi", "Nandini", "Isha", "Tanvi",
         "Mohammed", "Farhan", "Imran", "Zoya", "Ayesha", "Gurpreet", "Harpreet", "Simran", "Joseph", "Maria"]
LAST = ["Sharma", "Verma", "Gupta", "Iyer", "Nair", "Reddy", "Rao", "Patel", "Shah", "Mehta", "Singh",
        "Kumar", "Das", "Banerjee", "Chatterjee", "Mukherjee", "Joshi", "Kulkarni", "Deshmukh", "Pillai",
        "Menon", "Naidu", "Chowdhury", "Agarwal", "Bansal", "Kapoor", "Malhotra", "Khan", "Ansari", "Sheikh",
        "Gill", "Sandhu", "Fernandes", "D'Souza", "Thomas", "Mishra", "Pandey", "Tiwari", "Yadav", "Bhat",
        "Hegde", "Shetty", "Krishnan", "Subramanian", "Venkatesh", "Ghosh", "Sen", "Jain", "Saxena", "Chauhan"]

# accounts
N_ACCOUNTS_P = {"Retail": ([1, 2, 3], [0.65, 0.28, 0.07]),
                "Premium": ([1, 2, 3, 4], [0.20, 0.40, 0.30, 0.10]),
                "Business": ([1, 2, 3, 4], [0.25, 0.40, 0.25, 0.10])}
PRIMARY_TYPE = {"Retail": "Savings", "Premium": "Savings", "Business": "Current"}
EXTRA_TYPE_P = {"Retail": (["Savings", "Salary", "Fixed Deposit", "Current"], [0.30, 0.35, 0.25, 0.10]),
                "Premium": (["Savings", "Salary", "Fixed Deposit", "Current"], [0.25, 0.10, 0.40, 0.25]),
                "Business": (["Current", "Savings", "Fixed Deposit"], [0.50, 0.20, 0.30])}
# (median balance INR, lognormal sigma)
BAL = {("Savings", "Retail"): (22_000, 1.1), ("Savings", "Premium"): (350_000, 0.9), ("Savings", "Business"): (90_000, 1.1),
       ("Salary", "Retail"): (30_000, 1.0), ("Salary", "Premium"): (200_000, 0.9), ("Salary", "Business"): (60_000, 1.0),
       ("Current", "Retail"): (40_000, 1.1), ("Current", "Premium"): (400_000, 1.0), ("Current", "Business"): (600_000, 1.2),
       ("Fixed Deposit", "Retail"): (150_000, 0.8), ("Fixed Deposit", "Premium"): (1_500_000, 0.8),
       ("Fixed Deposit", "Business"): (2_500_000, 1.0)}

# transactions
SEG_RATE = {"Retail": 2.0, "Premium": 4.0, "Business": 9.0}                  # txns / active account / month
TYPE_RATE = {"Savings": 1.0, "Salary": 1.3, "Current": 1.4, "Fixed Deposit": 0.04}
TXN_TYPES = ["Deposit", "Withdrawal", "Transfer"]
TXN_TYPE_P = {"Retail": [0.30, 0.45, 0.25], "Premium": [0.30, 0.38, 0.32], "Business": [0.28, 0.27, 0.45],
              "FD": [0.55, 0.10, 0.35]}
CHANNELS = ["Branch", "ATM", "Online", "Mobile"]
CHANNEL_P = {"Deposit": [0.30, 0.22, 0.18, 0.30], "Withdrawal": [0.12, 0.50, 0.13, 0.25],
             "Transfer": [0.04, 0.00, 0.46, 0.50]}
HOUR_W = {"ATM": [1, .5, .4, .3, .3, 1, 3, 5, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 5, 4, 3, 2],
          "Branch": [0] * 9 + [1, 2, 2, 2, 1.5, 2, 2, 2] + [0] * 7,
          "Online": [.4, .2, .1, .1, .1, .4, 1, 2, 3, 4, 4, 4, 4, 4, 4, 4, 4, 5, 6, 7, 8, 7, 4, 1.5],
          "Mobile": [.4, .2, .1, .1, .1, .4, 1, 2, 3, 4, 4, 4, 4, 4, 4, 4, 4, 5, 6, 7, 8, 7, 4, 1.5]}
TYPE_AMT = {"Deposit": 1.5, "Withdrawal": 0.8, "Transfer": 1.0}
CHAN_AMT = {"Branch": 2.0, "ATM": 1.0, "Online": 1.0, "Mobile": 0.9}
SEG_MED = {"Retail": 1_800, "Premium": 7_000, "Business": 15_000}
SEG_SIG = {"Retail": 0.9, "Premium": 1.0, "Business": 1.1}
MONTH_W = {1: .95, 2: .90, 3: 1.0, 4: 1.0, 5: 1.0, 6: .95, 7: 1.0, 8: 1.0, 9: 1.05, 10: 1.15, 11: 1.2, 12: 1.25}
VERY_LARGE = 500_000          # reference threshold for the "very large amount" fraud rule

# loans
LOAN_P = {"Retail": 0.16, "Premium": 0.30, "Business": 0.32}
LOAN_TYPE_P = {"Retail": (["Personal", "Auto", "Education", "Home"], [0.35, 0.20, 0.20, 0.25]),
               "Premium": (["Home", "Auto", "Personal", "Education", "Business"], [0.45, 0.20, 0.20, 0.05, 0.10]),
               "Business": (["Business", "Auto", "Personal", "Home"], [0.80, 0.10, 0.05, 0.05])}
LOAN_PRINCIPAL = {"Home": (3_500_000, 0.6, 500_000, 15_000_000), "Personal": (300_000, 0.7, 50_000, 2_000_000),
                  "Auto": (600_000, 0.5, 100_000, 2_500_000), "Education": (800_000, 0.6, 100_000, 4_000_000),
                  "Business": (3_000_000, 0.9, 500_000, 50_000_000)}
LOAN_TENURE = {"Home": ([120, 180, 240, 300, 360], [.10, .20, .35, .20, .15]),
               "Personal": ([12, 24, 36, 48, 60], [.10, .25, .30, .20, .15]),
               "Auto": ([36, 48, 60, 72, 84], [.10, .25, .35, .20, .10]),
               "Education": ([60, 84, 96, 120], [.25, .30, .25, .20]),
               "Business": ([24, 36, 60, 84, 120], [.15, .25, .30, .20, .10])}
LOAN_RATE = {"Home": (8.7, 0.5, 7.5, 10.5), "Personal": (13.0, 1.8, 10.0, 18.0), "Auto": (9.5, 0.8, 8.0, 12.0),
             "Education": (9.5, 0.9, 7.5, 12.0), "Business": (11.5, 1.2, 9.0, 15.0)}
# Loan outcome mix at batch 1: closed 28%, active & current 56%, overdue 12%, defaulted 4%
# Status rule: Closed -> fully repaid; Overdue -> 1..180 days overdue; Defaulted -> > 180 days overdue
DAYS_PER_MONTH = 30.4375
DEFAULT_DPD = 180

CUST_COLS = ["customer_id", "name", "date_of_birth", "city", "segment", "registration_date"]
ACC_COLS = ["account_id", "customer_id", "branch_id", "account_type", "balance", "open_date", "status"]
TXN_COLS = ["transaction_id", "account_id", "type", "amount", "timestamp", "channel"]
LOAN_COLS = ["loan_id", "customer_id", "branch_id", "loan_type", "principal", "tenure_months", "interest_rate",
             "amount_repaid", "days_overdue", "status", "disbursement_date"]
BR_COLS = ["branch_id", "name", "city", "manager", "opening_date"]


# ----------------------------------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------------------------------
def pick_from(rng, table):
    vals, p = table
    return rng.choice(vals, p=p)


def person_name(rng, n):
    return [f"{a} {b}" for a, b in zip(rng.choice(FIRST, n), rng.choice(LAST, n))]


def draw_cat(rng, keys, table):
    """Vectorised categorical draw: table = {key: (values, probs)}"""
    keys = np.asarray(keys, dtype=object)
    out = np.empty(len(keys), dtype=object)
    for k, (vals, p) in table.items():
        m = keys == k
        if m.any():
            out[m] = rng.choice(vals, size=int(m.sum()), p=p)
    return out


def day_weights(days):
    w = np.array([MONTH_W[m] for m in days.month], dtype=float)
    w *= np.where(days.dayofweek == 6, 0.5, np.where(days.dayofweek == 5, 0.8, 1.0))
    w *= np.where((days.day <= 5) | (days.day >= 28), 1.2, 1.0)          # salary / month-end activity
    return w


def principal_paid(P, annual_rate, n, k):
    """Principal repaid after k EMI instalments (standard amortisation)."""
    r = annual_rate / 1200.0
    k = min(max(int(k), 0), n)
    if r == 0:
        return P * k / n
    gn, gk = (1 + r) ** n, (1 + r) ** k
    return P - P * (gn - gk) / (gn - 1)


def next_num(series, prefix):
    return int(series.str[len(prefix):].astype(int).max()) + 1 if len(series) else 1


def fmt_id(prefix, n, width):
    return f"{prefix}{n:0{width}d}"


# ----------------------------------------------------------------------------------------------
# Entity generators
# ----------------------------------------------------------------------------------------------
def gen_branches(rng, start_id, city_counts, open_from, open_to):
    rows, nid = [], start_id
    for city, cnt in city_counts.items():
        areas = rng.permutation(AREAS)[:cnt]
        for a in areas:
            od = pd.Timestamp(open_from) + pd.Timedelta(days=int(rng.integers(0, (pd.Timestamp(open_to) - pd.Timestamp(open_from)).days + 1)))
            rows.append({"branch_id": fmt_id("BR", nid, 3), "name": f"Bank360 {city} {a}", "city": city,
                         "manager": person_name(rng, 1)[0], "opening_date": od})
            nid += 1
    return pd.DataFrame(rows)


def gen_customers(rng, n, start_id, reg_start, reg_end, recency_beta):
    seg = rng.choice(SEGMENTS, n, p=SEG_P)
    city = rng.choice(CITIES, n, p=CITY_P)
    span = (pd.Timestamp(reg_end) - pd.Timestamp(reg_start)).days
    reg = pd.Timestamp(reg_start) + pd.to_timedelta((rng.beta(*recency_beta, n) * span).astype(int), unit="D")
    age = np.where(seg == "Retail", rng.normal(36, 11, n), np.where(seg == "Premium", rng.normal(45, 10, n), rng.normal(42, 9, n)))
    age = np.clip(age, 18.5, 78)
    dob = reg - pd.to_timedelta((age * 365.25).astype(int), unit="D")
    return pd.DataFrame({"customer_id": [fmt_id("CUST", start_id + i, 6) for i in range(n)], "name": person_name(rng, n),
                         "date_of_birth": dob, "city": city, "segment": seg, "registration_date": reg})


def assign_home_branch(rng, cust, branches):
    by_city = {c: g.branch_id.values for c, g in branches.groupby("city")}
    all_b = branches.branch_id.values
    out = {}
    for cid, city in zip(cust.customer_id, cust.city):
        out[cid] = rng.choice(by_city[city]) if (city in by_city and rng.random() < 0.90) else rng.choice(all_b)
    return out


def gen_accounts(rng, cust, home, branches, as_of, start_id, extra=False, open_from=None):
    """extra=False: full account set per customer. extra=True: exactly one additional account per customer,
    opened between open_from and as_of."""
    as_of = pd.Timestamp(as_of)
    by_city = {c: g.branch_id.values for c, g in branches.groupby("city")}
    recs = []
    for c in cust.itertuples():
        seg = c.segment
        n = 1 if extra else int(pick_from(rng, N_ACCOUNTS_P[seg]))
        for j in range(n):
            if j == 0 and not extra:
                atype = PRIMARY_TYPE[seg]
                od = c.registration_date + pd.Timedelta(days=int(rng.integers(0, 15)))
            else:
                atype = pick_from(rng, EXTRA_TYPE_P[seg])
                if extra:
                    od = pd.Timestamp(open_from) + pd.Timedelta(days=int(rng.integers(0, (as_of - pd.Timestamp(open_from)).days + 1)))
                else:
                    gap = max((as_of - c.registration_date).days, 1)
                    od = c.registration_date + pd.Timedelta(days=int(rng.beta(1, 1.8) * gap))
            od = min(od, as_of)
            br = home[c.customer_id] if rng.random() < 0.85 else rng.choice(by_city.get(c.city, branches.branch_id.values))
            recs.append((c.customer_id, seg, br, atype, od))
    df = pd.DataFrame(recs, columns=["customer_id", "segment", "branch_id", "account_type", "open_date"])
    n = len(df)
    df.insert(0, "account_id", [fmt_id("ACC", start_id + i, 8) for i in range(n)])
    med = np.array([BAL[(t, s)][0] for t, s in zip(df.account_type, df.segment)])
    sig = np.array([BAL[(t, s)][1] for t, s in zip(df.account_type, df.segment)])
    bal = med * np.exp(sig * rng.standard_normal(n))
    age = (as_of - df.open_date).dt.days.values
    r = rng.random(n)
    status = np.where((r < 0.08) & (age >= 220), "Dormant", np.where((r >= 0.08) & (r < 0.14) & (age >= 90), "Closed", "Active"))
    last = np.full(n, as_of.to_datetime64(), dtype="datetime64[ns]")
    dorm = status == "Dormant"
    clos = status == "Closed"
    last[dorm] = (as_of - pd.to_timedelta(rng.integers(190, 700, int(dorm.sum())), unit="D")).values
    close_off = (rng.random(int(clos.sum())) * (age[clos] - 60) + 60).astype(int)
    last[clos] = (df.open_date[clos] + pd.to_timedelta(close_off, unit="D")).values
    last = pd.to_datetime(last)
    last = pd.Series(np.maximum(last.values, df.open_date.values), index=df.index)
    bal = np.where(dorm, bal * 0.5, bal)
    bal = np.where(clos, 0.0, bal)
    df["balance"] = np.round(bal, 2)
    df["status"] = status
    df["last_activity"] = last
    return df


def gen_transactions(rng, acc, w_start, w_end, start_id):
    """acc: account_id, segment, account_type, open_date, last_activity. Returns natural (non-fraud) txns."""
    ws, we = pd.Timestamp(w_start), pd.Timestamp(w_end)
    days = pd.date_range(ws, we, freq="D")
    D = len(days)
    W = day_weights(days)
    C = np.concatenate([[0.0], np.cumsum(W)])
    start = acc.open_date.clip(lower=ws)
    end = acc.last_activity.clip(upper=we)
    valid = (start <= end).values
    si = np.clip((start - ws).dt.days.values, 0, D - 1)
    ei = np.clip((end - ws).dt.days.values, 0, D - 1)
    seg = acc.segment.values
    atype = acc.account_type.values
    rate = (np.array([SEG_RATE[s] for s in seg]) * np.array([TYPE_RATE[t] for t in atype])
            * rng.gamma(1.5, 1 / 1.5, len(acc)))
    lam = rate * (C[ei + 1] - C[si]) / W.mean() / DAYS_PER_MONTH
    lam[~valid] = 0
    n = rng.poisson(lam)
    idx = np.repeat(np.arange(len(acc)), n)
    m = len(idx)
    u = C[si[idx]] + rng.random(m) * (C[ei[idx] + 1] - C[si[idx]])
    day_i = np.clip(np.searchsorted(C, u, side="right") - 1, 0, D - 1)
    s_seg, s_type = seg[idx], atype[idx]
    ttype = draw_cat(rng, np.where(s_type == "Fixed Deposit", "FD", s_seg), {k: (TXN_TYPES, p) for k, p in TXN_TYPE_P.items()})
    chan = draw_cat(rng, ttype, {k: (CHANNELS, p) for k, p in CHANNEL_P.items()})
    hour = np.zeros(m, dtype=int)
    for ch, w in HOUR_W.items():
        mk = chan == ch
        if mk.any():
            w = np.array(w, float)
            hour[mk] = rng.choice(24, int(mk.sum()), p=w / w.sum())
    sec = hour * 3600 + rng.integers(0, 3600, m)
    ts = ws.to_datetime64() + day_i.astype("timedelta64[D]") + sec.astype("timedelta64[s]")
    mu = np.log([SEG_MED[s] for s in s_seg])
    sg = np.array([SEG_SIG[s] for s in s_seg])
    amt = np.exp(mu + sg * rng.standard_normal(m))
    amt *= np.array([TYPE_AMT[t] for t in ttype]) * np.array([CHAN_AMT[c] for c in chan])
    amt = np.where(s_type == "Fixed Deposit", amt * 6, amt)
    atm = chan == "ATM"
    rnd = rng.random(m) < 0.45
    amt = np.where(atm, np.clip(np.round(amt / 100) * 100, 100, 25_000), amt)
    amt = np.where(~atm & rnd, np.maximum(np.round(amt / 100) * 100, 100), amt)
    amt = np.round(np.clip(amt, 10, 5_000_000), 2)
    return pd.DataFrame({"account_id": acc.account_id.values[idx], "type": ttype, "amount": amt, "timestamp": ts,
                         "channel": chan, "_fraud_pattern": None})


def inject_fraud(rng, nat, seg_of, fd_accounts):
    """Add labelled suspicious transactions. Positions/accounts are borrowed from natural rows so every
    injected txn lies inside its account's valid active period."""
    n = len(nat)
    pool = nat[~nat.account_id.isin(fd_accounts)].reset_index(drop=True)

    def take(k):
        return pool.iloc[rng.integers(0, len(pool), k)].reset_index(drop=True)

    def build(base, hour, minute_sec, ttype, amt, chan, pattern):
        day = base.timestamp.dt.normalize()
        ts = day + pd.to_timedelta(np.asarray(hour) * 3600 + np.asarray(minute_sec), unit="s")
        return pd.DataFrame({"account_id": base.account_id.values, "type": ttype, "amount": np.round(amt, 2),
                             "timestamp": ts.values, "channel": chan, "_fraud_pattern": pattern})

    parts = []
    # 1) amount far above the customer's normal level
    k = max(5, round(0.0015 * n)); b = take(k)
    med = np.array([SEG_MED[seg_of[a]] for a in b.account_id])
    amt = np.minimum(med * rng.uniform(25, 80, k), 450_000)
    t = rng.choice(["Withdrawal", "Transfer"], k)
    ch = np.where(t == "Transfer", rng.choice(["Online", "Mobile"], k), rng.choice(["Online", "Mobile", "Branch"], k))
    hr = np.where(ch == "Branch", rng.integers(10, 16, k), rng.integers(8, 22, k))
    parts.append(build(b, hr, rng.integers(0, 3600, k), t, amt, ch, "amount_spike"))
    # 2) very large amount (>= 5 lakh), daytime
    k = max(3, round(0.0005 * n)); b = take(k)
    amt = np.exp(rng.uniform(np.log(550_000), np.log(2_500_000), k))
    t = rng.choice(["Transfer", "Withdrawal"], k, p=[0.6, 0.4])
    ch = np.where(t == "Transfer", rng.choice(["Online", "Mobile"], k), "Branch")
    hr = rng.integers(10, 16, k)
    parts.append(build(b, hr, rng.integers(0, 3600, k), t, amt, ch, "very_large_amount"))
    # 3) odd-hour activity (00:00-04:59), moderately elevated amounts
    k = max(5, round(0.0012 * n)); b = take(k)
    med = np.array([SEG_MED[seg_of[a]] for a in b.account_id])
    amt = med * rng.uniform(3, 12, k)
    t = rng.choice(["Withdrawal", "Transfer"], k)
    ch = np.where(t == "Withdrawal", rng.choice(["ATM", "Online", "Mobile"], k), rng.choice(["Online", "Mobile"], k))
    amt = np.where(ch == "ATM", np.clip(np.round(amt / 100) * 100, 100, 20_000), amt)
    parts.append(build(b, rng.integers(0, 5, k), rng.integers(0, 3600, k), t, amt, ch, "odd_hour"))
    # 4) odd-hour AND very large
    k = max(3, round(0.0003 * n)); b = take(k)
    amt = np.exp(rng.uniform(np.log(550_000), np.log(1_500_000), k))
    parts.append(build(b, rng.integers(0, 5, k), rng.integers(0, 3600, k), "Transfer", amt,
                       rng.choice(["Online", "Mobile"], k), "odd_hour_very_large"))
    # 5) bursts: 6-14 txns on one account within <10 minutes
    nb = max(3, round(0.0003 * n)); b = take(nb)
    for i in range(nb):
        kk = int(rng.integers(6, 15))
        row = b.iloc[[i]].reset_index(drop=True)
        base = pd.concat([row] * kk, ignore_index=True)
        start_h = int(rng.choice([*range(8, 22), 0, 1, 2, 3], p=None)) if rng.random() < 0.75 else int(rng.integers(0, 4))
        offs = np.cumsum(rng.integers(5, 40, kk)) + int(rng.integers(0, 3000))
        if rng.random() < 0.5:
            ch, t = np.full(kk, "ATM"), np.full(kk, "Withdrawal")
            amt = rng.integers(50, 201, kk) * 100.0
        else:
            ch, t = np.full(kk, rng.choice(["Online", "Mobile"])), np.full(kk, "Transfer")
            amt = rng.uniform(3_000, 60_000, kk)
        parts.append(build(base, np.full(kk, start_h), offs, t, amt, ch, "burst"))
    return pd.concat(parts, ignore_index=True)


def sample_loan_terms(rng, seg):
    lt = pick_from(rng, LOAN_TYPE_P[seg])
    med, sg, lo, hi = LOAN_PRINCIPAL[lt]
    P = float(np.clip(round(med * math.exp(sg * rng.standard_normal()) / 10_000) * 10_000, lo, hi))
    n = int(pick_from(rng, LOAN_TENURE[lt]))
    mu, sd, rlo, rhi = LOAN_RATE[lt]
    r = float(np.clip(round(rng.normal(mu, sd) * 20) / 20, rlo, rhi))
    return lt, P, n, r


def gen_initial_loans(rng, cust, home, as_of, start_id):
    as_of = pd.Timestamp(as_of)
    D = DAYS_PER_MONTH
    rows, nid = [], start_id
    for c in cust.itertuples():
        if rng.random() > LOAN_P[c.segment]:
            continue
        for _ in range(1 + int(rng.random() < 0.15)):
            lo = max(c.registration_date, pd.Timestamp("2018-01-01"))
            avail = (as_of - lo).days
            if avail < 90:
                continue
            lt, P, n, r = sample_loan_terms(rng, c.segment)
            u = rng.random()
            outcome = "closed" if u < .28 else "active" if u < .84 else "overdue" if u < .96 else "default"
            dpd, elapsed = 0, None
            if outcome == "closed":
                lo_d, hi_d = int(n * D) + 10, min(avail, int(n * D) + 560)
                if lo_d <= hi_d:
                    elapsed = int(rng.integers(lo_d, hi_d + 1))
                else:
                    outcome = "active"
            if outcome in ("overdue", "default"):
                b = rng.random()
                dpd = int(rng.integers(1, 31) if b < .5 else rng.integers(31, 91) if b < .88 else rng.integers(91, DEFAULT_DPD + 1)) \
                    if outcome == "overdue" else int(rng.integers(DEFAULT_DPD + 1, 721))
                lo_d, hi_d = dpd + 61, min(avail, int(n * D) + 365)
                if lo_d <= hi_d:
                    elapsed = int(rng.integers(lo_d, hi_d + 1))
                else:
                    outcome, dpd = "active", 0
            if outcome == "active":
                hi_d = min(avail, int((n - 1) * D))
                if hi_d < 35:
                    continue
                elapsed = int(rng.integers(35, hi_d + 1))
            em = int(elapsed / D)
            if outcome == "closed":
                p, status = n, "Closed"
            elif outcome == "active":
                p, status = em, "Active"
                if rng.random() < .08:
                    p = min(n - 1, em + int(rng.integers(1, 7)))
            else:
                p = max(0, min(em, n) - math.ceil(dpd / D))
                status = "Defaulted" if dpd > DEFAULT_DPD else "Overdue"
            rows.append({"loan_id": fmt_id("LN", nid, 6), "customer_id": c.customer_id, "branch_id": home[c.customer_id],
                         "loan_type": lt, "principal": P, "tenure_months": n, "interest_rate": r,
                         "amount_repaid": round(principal_paid(P, r, n, p), 2), "days_overdue": dpd, "status": status,
                         "disbursement_date": as_of - pd.Timedelta(days=elapsed), "_paid_installments": p})
            nid += 1
    return pd.DataFrame(rows)


def gen_new_loans(rng, cust, home, w_start, w_end, start_id):
    rows = []
    span = (pd.Timestamp(w_end) - pd.Timestamp(w_start)).days
    for i, c in enumerate(cust.itertuples()):
        lt, P, n, r = sample_loan_terms(rng, c.segment)
        dd = max(pd.Timestamp(w_start) + pd.Timedelta(days=int(rng.integers(0, span + 1))), c.registration_date)
        rows.append({"loan_id": fmt_id("LN", start_id + i, 6), "customer_id": c.customer_id, "branch_id": home[c.customer_id],
                     "loan_type": lt, "principal": P, "tenure_months": n, "interest_rate": r, "amount_repaid": 0.0,
                     "days_overdue": 0, "status": "Active", "disbursement_date": dd, "_paid_installments": 0})
    return pd.DataFrame(rows)


def advance_loans(rng, loans, log):
    """One month of repayments on every non-closed loan. Returns changed rows."""
    out = loans.copy()
    changed = []
    for i in out.index:
        row = out.loc[i]
        if row.status == "Closed":
            continue
        n, P, r = int(row.tenure_months), float(row.principal), float(row.interest_rate)
        p, d, st = int(row._paid_installments), int(row.days_overdue), row.status
        old = (row.status, row.days_overdue, row.amount_repaid)
        u = rng.random()
        if st == "Active":
            if u < 0.03:
                d, st = int(rng.integers(5, 31)), "Overdue"
            else:
                p = min(n, p + 1 + (int(rng.integers(1, 4)) if rng.random() < 0.05 else 0))
        elif st == "Overdue":
            if u < 0.35:                                     # customer cures, catches up
                p, d, st = min(n, p + math.ceil(d / DAYS_PER_MONTH) + 1), 0, "Active"
            else:
                d += 31
                st = "Defaulted" if d > DEFAULT_DPD else "Overdue"
        else:                                                # Defaulted
            d += 31
        if p >= n and d == 0:
            st, p = "Closed", n
        rep = P if st == "Closed" else round(principal_paid(P, r, n, p), 2)
        out.loc[i, ["_paid_installments", "days_overdue", "status", "amount_repaid"]] = [p, d, st, rep]
        changed.append(i)
        if (st, d) != (old[0], old[1]):
            log.append(("loan", row.loan_id, "status/days_overdue", f"{old[0]}/{old[1]}", f"{st}/{d}"))
    return out, out.loc[changed]


# ----------------------------------------------------------------------------------------------
# Controlled data-quality issues (RAW is "as-is"; STAGING must clean these)
# ----------------------------------------------------------------------------------------------
def messy_case(rng, s, rate):
    vals = np.array(s.astype(object).values, dtype=object, copy=True)
    idx = np.where(rng.random(len(vals)) < rate)[0]
    for i, c in zip(idx, rng.integers(0, 4, len(idx))):
        v = vals[i]
        vals[i] = [v.upper(), v.lower(), " " + v, v + " "][c]
    out = pd.Series(vals, index=s.index)
    return out, int((out != s.astype(object)).sum())


def add_dups(rng, df, rate):
    k = int(len(df) * rate)
    if k == 0:
        return df, 0
    dup = df.iloc[rng.choice(len(df), k, replace=False)].copy()
    dup.index = dup.index + 0.5
    return pd.concat([df, dup]).sort_index(kind="stable").reset_index(drop=True), k


def add_dirt(rng, name, df, manifest):
    m = {}
    if name == "customers":
        df["segment"], m["segment_case_whitespace"] = messy_case(rng, df.segment, 0.03)
        df["name"], m["name_case_whitespace"] = messy_case(rng, df.name, 0.01)
        nm = rng.random(len(df)) < 0.004
        df.loc[nm, "city"] = np.nan
        m["city_null"] = int(nm.sum())
        df, m["duplicate_rows"] = add_dups(rng, df, 0.005)
    elif name == "accounts":
        df["status"], m["status_case_whitespace"] = messy_case(rng, df.status, 0.02)
        df["account_type"], m["account_type_case_whitespace"] = messy_case(rng, df.account_type, 0.01)
        df, m["duplicate_rows"] = add_dups(rng, df, 0.003)
    elif name == "transactions":
        df["type"], m["type_case_whitespace"] = messy_case(rng, df.type, 0.01)
        df["channel"], m["channel_case_whitespace"] = messy_case(rng, df.channel, 0.01)
        df, m["duplicate_rows"] = add_dups(rng, df, 0.0015)
    elif name == "loans":
        df["status"], m["status_case_whitespace"] = messy_case(rng, df.status, 0.02)
        df["loan_type"], m["loan_type_case_whitespace"] = messy_case(rng, df.loan_type, 0.01)
        df, m["duplicate_rows"] = add_dups(rng, df, 0.004)
    manifest[name] = m
    return df


# ----------------------------------------------------------------------------------------------
# State / IO
# ----------------------------------------------------------------------------------------------
DATE_COLS = {"customers": ["date_of_birth", "registration_date"], "accounts": ["open_date"],
             "loans": ["disbursement_date"], "branches": ["opening_date"]}


def save_state(state_dir, st, meta):
    state_dir.mkdir(parents=True, exist_ok=True)
    for k, df in st.items():
        df.to_csv(state_dir / f"{k}.csv", index=False)
    (state_dir / "meta.json").write_text(json.dumps(meta, indent=2))


def load_state(state_dir):
    st = {}
    for k, dc in DATE_COLS.items():
        st[k] = pd.read_csv(state_dir / f"{k}.csv", parse_dates=dc)
    return st, json.loads((state_dir / "meta.json").read_text())


def to_out(df, cols, name):
    df = df[cols].copy()
    for c in DATE_COLS.get(name, []):
        if c in df:
            df[c] = pd.to_datetime(df[c]).dt.strftime("%Y-%m-%d")
    if "timestamp" in df:
        df["timestamp"] = pd.to_datetime(df["timestamp"]).dt.strftime("%Y-%m-%d %H:%M:%S")
    return df


# ----------------------------------------------------------------------------------------------
# Batch runners
# ----------------------------------------------------------------------------------------------
def txn_accounts(accounts, customers):
    a = accounts[accounts.status == "Active"].merge(customers[["customer_id", "segment"]], on="customer_id")
    return a


def finish_txns(rng, nat, seg_of, fd_acc, start_id):
    fr = inject_fraud(rng, nat, seg_of, fd_acc)
    allt = pd.concat([nat, fr], ignore_index=True).sort_values("timestamp", kind="stable").reset_index(drop=True)
    allt.insert(0, "transaction_id", [fmt_id("TXN", start_id + i, 8) for i in range(len(allt))])
    truth = allt.loc[allt._fraud_pattern.notna(), ["transaction_id", "_fraud_pattern"]].rename(columns={"_fraud_pattern": "fraud_pattern"})
    return allt, truth


def run_batch1(rng, n_customers):
    as_of, w_start = pd.Timestamp("2025-12-31"), pd.Timestamp("2025-01-01")
    branches = gen_branches(rng, 1, CITY_BRANCHES, "2004-01-01", "2022-12-31")
    cust = gen_customers(rng, n_customers, 1, "2015-01-01", "2025-12-15", (1.4, 1.0))
    home = assign_home_branch(rng, cust, branches)
    acc = gen_accounts(rng, cust, home, branches, as_of, 1)
    a = acc.drop(columns=["segment"]).merge(cust[["customer_id", "segment"]], on="customer_id")
    nat = gen_transactions(rng, a[["account_id", "segment", "account_type", "open_date", "last_activity"]], w_start, as_of, 1)
    seg_of = dict(zip(a.account_id, a.segment))
    fd = set(a.account_id[a.account_type == "Fixed Deposit"])
    txns, truth = finish_txns(rng, nat, seg_of, fd, 1)
    loans = gen_initial_loans(rng, cust, home, as_of, 1)
    st = {"customers": cust, "accounts": acc[ACC_COLS], "loans": loans, "branches": branches}
    delta = {"customers": cust, "accounts": acc[ACC_COLS], "loans": loans, "branches": branches}
    meta = {"batch": 1, "as_of": str(as_of.date()), "next_txn": len(txns) + 1}
    return st, delta, txns, truth, meta, []


def run_batch_n(rng, n, st, meta):
    log = []
    cust, acc, loans, br = st["customers"].copy(), st["accounts"].copy(), st["loans"].copy(), st["branches"].copy()
    w_start = pd.Timestamp(meta["as_of"]) + pd.Timedelta(days=1)
    w_end = w_start + pd.offsets.MonthEnd(0)
    # --- branches: 1 new, 2 manager changes
    nb = gen_branches(rng, next_num(br.branch_id, "BR"), {str(rng.choice(CITIES, p=CITY_P)): 1}, w_start, w_start)
    mgr_idx = rng.choice(br.index, 2, replace=False)
    for i in mgr_idx:
        old = br.at[i, "manager"]
        br.at[i, "manager"] = person_name(rng, 1)[0]
        log.append(("branch", br.at[i, "branch_id"], "manager", old, br.at[i, "manager"]))
    br_delta = pd.concat([br.loc[mgr_idx], nb], ignore_index=True)
    br = pd.concat([br, nb], ignore_index=True)
    # --- new customers + accounts
    n_new = round(0.025 * len(cust))
    ncust = gen_customers(rng, n_new, next_num(cust.customer_id, "CUST"), w_start, w_end, (1, 1))
    home = dict(acc.sort_values("open_date").groupby("customer_id").branch_id.first())
    home.update(assign_home_branch(rng, ncust, br))
    nacc = gen_accounts(rng, ncust, home, br, w_end, next_num(acc.account_id, "ACC"))
    # --- extra accounts for existing active customers
    elig = cust[cust.customer_id.isin(acc.customer_id[acc.status == "Active"])]
    ext_c = elig.sample(round(0.012 * len(elig)), random_state=int(rng.integers(1_000_000)))
    xacc = gen_accounts(rng, ext_c, home, br, w_end, next_num(acc.account_id, "ACC") + len(nacc), extra=True, open_from=w_start)
    new_acc = pd.concat([nacc, xacc], ignore_index=True)
    new_acc["status"] = "Active"
    # --- customer changes (segment, city)
    old_ids = cust.customer_id.values
    seg_idx = rng.choice(cust.index, round(0.012 * len(cust)), replace=False)
    trans = {"Retail": (["Premium", "Business"], [.85, .15]), "Premium": (["Business", "Retail"], [.5, .5]), "Business": (["Premium"], [1.0])}
    for i in seg_idx:
        o = cust.at[i, "segment"]
        cust.at[i, "segment"] = pick_from(rng, trans[o])
        log.append(("customer", cust.at[i, "customer_id"], "segment", o, cust.at[i, "segment"]))
    city_idx = rng.choice(cust.index, round(0.008 * len(cust)), replace=False)
    for i in city_idx:
        o = cust.at[i, "city"]
        cust.at[i, "city"] = rng.choice([c for c in CITIES if c != o])
        log.append(("customer", cust.at[i, "customer_id"], "city", o, cust.at[i, "city"]))
    chg_c = cust.loc[sorted(set(seg_idx) | set(city_idx))]
    # --- account changes (status, type)
    chg_idx = []
    def pick(mask, frac):
        pool = acc.index[mask]
        return list(rng.choice(pool, max(1, round(frac * len(pool))), replace=False))
    act = (acc.status == "Active") & (acc.account_type != "Fixed Deposit")
    to_dorm = pick(act, 0.006); to_clos = pick(act & ~acc.index.isin(to_dorm), 0.003)
    react = pick(acc.status == "Dormant", 0.08)
    dclose = pick((acc.status == "Dormant") & ~acc.index.isin(react), 0.02)
    to_type = pick((acc.status == "Active") & (acc.account_type == "Savings"), 0.002)
    for idxs, new in ((to_dorm, "Dormant"), (to_clos, "Closed"), (react, "Active"), (dclose, "Closed")):
        for i in idxs:
            o = acc.at[i, "status"]
            acc.at[i, "status"] = new
            acc.at[i, "balance"] = 0.0 if new == "Closed" else round(acc.at[i, "balance"] * rng.uniform(0.9, 1.15), 2)
            log.append(("account", acc.at[i, "account_id"], "status", o, new))
    for i in to_type:
        o = acc.at[i, "account_type"]
        acc.at[i, "account_type"] = rng.choice(["Salary", "Current"])
        log.append(("account", acc.at[i, "account_id"], "account_type", o, acc.at[i, "account_type"]))
    chg_idx = sorted(set(to_dorm + to_clos + react + dclose + to_type))
    acc_delta = pd.concat([new_acc[ACC_COLS], acc.loc[chg_idx, ACC_COLS]], ignore_index=True)
    # transactions this month: Active accounts in final state (new accounts included)
    acc_all = pd.concat([acc, new_acc[ACC_COLS]], ignore_index=True)
    cust_all = pd.concat([cust, ncust], ignore_index=True)
    a = txn_accounts(acc_all, cust_all)
    a["last_activity"] = w_end
    nat = gen_transactions(rng, a[["account_id", "segment", "account_type", "open_date", "last_activity"]], w_start, w_end, meta["next_txn"])
    txns, truth = finish_txns(rng, nat, dict(zip(a.account_id, a.segment)), set(a.account_id[a.account_type == "Fixed Deposit"]), meta["next_txn"])
    # loans: repayments on all open loans + a few new disbursements
    loans2, loan_changed = advance_loans(rng, loans, log)
    pick_c = cust_all.sample(round(0.007 * len(cust_all)), random_state=int(rng.integers(1_000_000)))
    nloans = gen_new_loans(rng, pick_c, home, w_start, w_end, next_num(loans.loan_id, "LN"))
    loans_final = pd.concat([loans2, nloans], ignore_index=True)
    loan_delta = pd.concat([loan_changed, nloans], ignore_index=True)
    st2 = {"customers": cust_all, "accounts": acc_all, "loans": loans_final, "branches": br}
    delta = {"customers": pd.concat([ncust, chg_c], ignore_index=True), "accounts": acc_delta, "loans": loan_delta, "branches": br_delta}
    meta2 = {"batch": n, "as_of": str(w_end.date()), "next_txn": meta["next_txn"] + len(txns)}
    return st2, delta, txns, truth, meta2, log


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--batch", type=int, required=True)
    ap.add_argument("--out", default="data")
    ap.add_argument("--seed", type=int, default=360)
    ap.add_argument("--customers", type=int, default=5000)
    ap.add_argument("--no-dirt", action="store_true")
    a = ap.parse_args()

    out = Path(a.out)
    rng = np.random.default_rng([a.seed, a.batch])
    if a.batch == 1:
        st, delta, txns, truth, meta, log = run_batch1(rng, a.customers)
    else:
        st, meta0 = load_state(out / "_state")
        if meta0["batch"] != a.batch - 1:
            raise SystemExit(f"State is at batch {meta0['batch']}; run batch {meta0['batch'] + 1} next.")
        st, delta, txns, truth, meta, log = run_batch_n(rng, a.batch, st, meta0)

    bdir = out / f"batch{a.batch}"
    gdir = out / "_ground_truth"
    bdir.mkdir(parents=True, exist_ok=True)
    gdir.mkdir(parents=True, exist_ok=True)
    manifest = {}
    cols = {"customers": CUST_COLS, "accounts": ACC_COLS, "loans": LOAN_COLS, "branches": BR_COLS, "transactions": TXN_COLS}
    frames = {**delta, "transactions": txns}
    drng = np.random.default_rng([a.seed, a.batch, 99])
    for name, df in frames.items():
        o = to_out(df, cols[name], name)
        if not a.no_dirt:
            o = add_dirt(drng, name, o.reset_index(drop=True), manifest)
        o.to_csv(bdir / f"{name}_batch{a.batch}.csv", index=False, float_format="%.2f")
        print(f"{name:13s} {len(o):>8,d} rows -> {bdir / f'{name}_batch{a.batch}.csv'}")

    truth.to_csv(gdir / f"injected_fraud_batch{a.batch}.csv", index=False)
    pd.DataFrame(log, columns=["entity", "entity_id", "field", "old_value", "new_value"]).to_csv(gdir / f"change_log_batch{a.batch}.csv", index=False)
    (gdir / f"data_quality_manifest_batch{a.batch}.json").write_text(json.dumps(manifest, indent=2))
    save_state(out / "_state", st, meta)
    print(f"as_of={meta['as_of']}  injected fraud txns={len(truth)}  tracked changes={len(log)}")


if __name__ == "__main__":
    main()
