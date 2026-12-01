#!/usr/bin/env python3
"""
Profile Bank360 CSV files BEFORE loading (row counts, nulls, duplicates, ranges) and validate
integrity + realism of the distributions.

    python profile_bank360.py --batch 1 [--data data]
Writes data/profiling_report_batchN.md and prints it. Exit code 1 if any hard check fails.
"""
import argparse
from pathlib import Path

import numpy as np
import pandas as pd

CANON = {
    "segment": ["Retail", "Premium", "Business"],
    "status_acc": ["Active", "Dormant", "Closed"],
    "account_type": ["Savings", "Current", "Salary", "Fixed Deposit"],
    "type": ["Deposit", "Withdrawal", "Transfer"],
    "channel": ["ATM", "Branch", "Online", "Mobile"],
    "loan_type": ["Home", "Personal", "Auto", "Education", "Business"],
    "status_loan": ["Active", "Closed", "Overdue", "Defaulted"],
}
ENT = ["customers", "accounts", "transactions", "loans", "branches"]
PK = {"customers": "customer_id", "accounts": "account_id", "transactions": "transaction_id", "loans": "loan_id", "branches": "branch_id"}
VERY_LARGE, SPIKE_X, BURST_N, BURST_MIN = 500_000, 10, 5, 10
lines, failures = [], []


def out(s=""):
    lines.append(s)


def check(name, ok, detail=""):
    out(f"- {'PASS' if ok else 'FAIL'} - {name}" + (f" ({detail})" if detail else ""))
    if not ok:
        failures.append(name)


def canon(s, allowed):
    m = {a.lower(): a for a in allowed}
    return s.astype(str).str.strip().str.lower().map(m)


def load(data, batches):
    d = {e: [] for e in ENT}
    for b in batches:
        for e in ENT:
            df = pd.read_csv(data / f"batch{b}" / f"{e}_batch{b}.csv", dtype=str, keep_default_na=True)
            df["_batch"] = b
            d[e].append(df)
    return {e: pd.concat(v, ignore_index=True) for e, v in d.items()}


def clean(raw):
    c = {k: v.copy() for k, v in raw.items()}
    c["customers"]["segment"] = canon(c["customers"].segment, CANON["segment"])
    c["customers"]["name"] = c["customers"].name.str.strip().str.title()
    c["accounts"]["status"] = canon(c["accounts"].status, CANON["status_acc"])
    c["accounts"]["account_type"] = canon(c["accounts"].account_type, CANON["account_type"])
    c["transactions"]["type"] = canon(c["transactions"].type, CANON["type"])
    c["transactions"]["channel"] = canon(c["transactions"].channel, CANON["channel"])
    c["loans"]["status"] = canon(c["loans"].status, CANON["status_loan"])
    c["loans"]["loan_type"] = canon(c["loans"].loan_type, CANON["loan_type"])
    for k in c:                                   # latest record per key wins
        c[k] = c[k].sort_values("_batch").drop_duplicates(PK[k], keep="last").reset_index(drop=True)
    num = {"accounts": ["balance"], "transactions": ["amount"], "loans": ["principal", "tenure_months", "interest_rate", "amount_repaid", "days_overdue"]}
    for k, cols in num.items():
        for col in cols:
            c[k][col] = pd.to_numeric(c[k][col])
    for k, cols in {"customers": ["date_of_birth", "registration_date"], "accounts": ["open_date"], "loans": ["disbursement_date"], "branches": ["opening_date"]}.items():
        for col in cols:
            c[k][col] = pd.to_datetime(c[k][col])
    c["transactions"]["timestamp"] = pd.to_datetime(c["transactions"].timestamp)
    return c


def file_profile(raw, batch):
    out(f"## 1. File profile - batch {batch} (raw, as delivered)")
    for e in ENT:
        df = raw[e][raw[e]._batch == batch].drop(columns="_batch")
        out(f"\n### {e}: {len(df):,} rows x {df.shape[1]} cols")
        out(f"- exact duplicate rows: {int(df.duplicated().sum())}; duplicate {PK[e]} values: {int(df[PK[e]].duplicated().sum())}")
        nulls = df.isna().sum()
        nulls = nulls[nulls > 0]
        out(f"- nulls: {dict(nulls) if len(nulls) else 'none'}")
        for col in df.columns:
            if col in ("name", "manager") or col == PK[e] or df[col].nunique() > 40:
                continue
            vc = df[col].value_counts(dropna=False)
            out(f"- `{col}` distinct raw values ({len(vc)}): " + ", ".join(f"{k!r}:{v}" for k, v in vc.head(14).items()))
        for col in df.columns:
            if col in ("balance", "amount", "principal", "interest_rate", "amount_repaid", "days_overdue", "tenure_months"):
                s = pd.to_numeric(df[col])
                out(f"- `{col}` range: min {s.min():,.2f} | p50 {s.median():,.2f} | p95 {s.quantile(.95):,.2f} | p99.9 {s.quantile(.999):,.2f} | max {s.max():,.2f}")


def integrity(c, batch):
    out("\n## 2. Integrity checks (cleaned, deduplicated, all batches up to this one)")
    cu, ac, tx, lo, br = c["customers"], c["accounts"], c["transactions"], c["loans"], c["branches"]
    check("accounts.customer_id -> customers", ac.customer_id.isin(cu.customer_id).all())
    check("accounts.branch_id -> branches", ac.branch_id.isin(br.branch_id).all())
    check("transactions.account_id -> accounts", tx.account_id.isin(ac.account_id).all())
    check("loans.customer_id -> customers", lo.customer_id.isin(cu.customer_id).all())
    check("loans.branch_id -> branches", lo.branch_id.isin(br.branch_id).all())
    check("all categorical values map to canonical set", all(c[e][col].notna().all() for e, col in
          [("customers", "segment"), ("accounts", "status"), ("accounts", "account_type"), ("transactions", "type"),
           ("transactions", "channel"), ("loans", "status"), ("loans", "loan_type")]))
    m = ac.merge(cu[["customer_id", "registration_date", "date_of_birth"]], on="customer_id")
    check("account open_date >= customer registration_date", (m.open_date >= m.registration_date).all())
    check("customer age at registration >= 18", ((m.registration_date - m.date_of_birth).dt.days / 365.25 >= 18).all())
    t = tx.merge(ac[["account_id", "open_date"]], on="account_id")
    check("no transaction before account open_date", (t.timestamp.dt.normalize() >= t.open_date).all())
    check("amounts > 0, balances >= 0", (tx.amount > 0).all() and (ac.balance >= 0).all())
    check("ATM transactions are never Transfers", not ((tx.channel == "ATM") & (tx.type == "Transfer")).any())
    check("ATM amounts <= 25,000", tx.loc[tx.channel == "ATM", "amount"].max() <= 25_000)
    check("Closed accounts have balance 0", (ac.loc[ac.status == "Closed", "balance"] == 0).all())
    lm = lo.merge(cu[["customer_id", "registration_date"]], on="customer_id")
    check("loan disbursement_date >= customer registration_date", (lm.disbursement_date >= lm.registration_date).all())
    check("0 <= amount_repaid <= principal", ((lo.amount_repaid >= 0) & (lo.amount_repaid <= lo.principal)).all())
    check("Closed loans: fully repaid and 0 days overdue", ((lo[lo.status == "Closed"].amount_repaid == lo[lo.status == "Closed"].principal)
                                                         & (lo[lo.status == "Closed"].days_overdue == 0)).all())
    check("Status rule: Active/Closed => 0 days; Overdue => 1..180; Defaulted => >180",
          ((lo.status.isin(["Active", "Closed"]) & (lo.days_overdue == 0)) | ((lo.status == "Overdue") & lo.days_overdue.between(1, 180))
           | ((lo.status == "Defaulted") & (lo.days_overdue > 180))).all())
    if batch == 1:
        last = tx.groupby("account_id").timestamp.max()
        dorm = ac[ac.status == "Dormant"].account_id
        recent = last.reindex(dorm).dropna()
        check("Dormant accounts have no txns in last 180 days", (recent <= pd.Timestamp("2025-12-31") - pd.Timedelta(days=180)).all())


def distributions(c, raw, batch):
    out("\n## 3. Distribution checks")
    cu, ac, tx, lo = c["customers"], c["accounts"], c["transactions"], c["loans"]
    out(f"\nCustomers by segment: {cu.segment.value_counts(normalize=True).round(3).to_dict()}")
    out(f"Customers by city: {cu.city.value_counts(normalize=True).round(3).to_dict()}")
    out(f"Accounts by status: {ac.status.value_counts(normalize=True).round(3).to_dict()}")
    out(f"Accounts by type: {ac.account_type.value_counts(normalize=True).round(3).to_dict()}")
    bal = ac[ac.status != "Closed"].merge(cu[["customer_id", "segment"]], on="customer_id").groupby("segment").balance.describe(percentiles=[.5, .95])[["50%", "95%", "max"]]
    out("\nBalance by segment (non-closed):\n```\n" + bal.round(0).to_string() + "\n```")
    # transactions in this batch only
    ids = set(raw["transactions"].loc[raw["transactions"]._batch == batch, "transaction_id"])
    tb = tx[tx.transaction_id.isin(ids)].merge(ac[["account_id", "customer_id", "status"]], on="account_id").merge(cu[["customer_id", "segment"]], on="customer_id")
    q = tb.amount.quantile([.5, .9, .99, .999])
    out(f"\nTransaction amount percentiles (INR): p50 {q[.5]:,.0f} | p90 {q[.9]:,.0f} | p99 {q[.99]:,.0f} | p99.9 {q[.999]:,.0f} | max {tb.amount.max():,.0f}")
    out(f"Share of txns >= {VERY_LARGE:,}: {(tb.amount >= VERY_LARGE).mean():.4%} ({int((tb.amount >= VERY_LARGE).sum())} rows)")
    months = max((tb.timestamp.max().to_period('M') - tb.timestamp.min().to_period('M')).n + 1, 1)
    per = tb.groupby("segment").size() / tb.groupby("segment").account_id.nunique() / months
    out(f"Txns per transacting account per month by segment: {per.round(2).to_dict()}")
    out("\nType x channel (row %):\n```\n" + (pd.crosstab(tb.type, tb.channel, normalize="index") * 100).round(1).to_string() + "\n```")
    out("\nMonthly volume / value:\n```\n" + tb.groupby(tb.timestamp.dt.to_period("M")).amount.agg(["count", "sum"]).round(0).to_string() + "\n```")
    h = tb.timestamp.dt.hour
    out(f"\nOdd-hour share (00:00-04:59): {(h < 5).mean():.2%}")
    # fraud rules (reference implementation of what dbt int_transaction_risk should do)
    tb = tb.sort_values(["account_id", "timestamp"]).reset_index(drop=True)
    hist = tx.merge(ac[["account_id", "customer_id"]], on="account_id").groupby("customer_id").amount.mean()   # all-history average
    avg = tb.customer_id.map(hist)
    tb["f_spike"] = tb.amount > SPIKE_X * avg
    tb["f_large"] = tb.amount >= VERY_LARGE
    tb["f_odd"] = tb.timestamp.dt.hour < 5
    ts = tb.timestamp.values.astype("datetime64[s]").astype("int64")
    burst = np.zeros(len(tb), bool)
    for _, g in tb.groupby("account_id").indices.items():
        if len(g) >= BURST_N:
            t = ts[g]
            for j in range(len(g) - BURST_N + 1):
                if t[j + BURST_N - 1] - t[j] <= BURST_MIN * 60:
                    burst[g[j:j + BURST_N]] = True
    tb["f_burst"] = burst
    flags = tb[["f_spike", "f_large", "f_odd", "f_burst"]]
    out(f"\nReference fraud rules (spike > {SPIKE_X}x customer avg, amount >= {VERY_LARGE:,}, 00-04h, >= {BURST_N} txns / {BURST_MIN} min):")
    out("Flag rates: " + ", ".join(f"{k}={v:.3%}" for k, v in flags.mean().items()) + f"; any flag={flags.any(axis=1).mean():.3%}")
    nflags = flags.sum(axis=1)
    out(f"Flags per txn: {nflags.value_counts().sort_index().to_dict()}")
    gt = Path(raw["_dir"]) / "_ground_truth" / f"injected_fraud_batch{batch}.csv"
    if gt.exists():
        g = pd.read_csv(gt)
        j = g.merge(tb[["transaction_id"] + list(flags.columns)], on="transaction_id", how="left")
        j["detected"] = j[list(flags.columns)].any(axis=1)
        out("\nInjected fraud vs reference rules (recall):\n```\n" + j.groupby("fraud_pattern").agg(rows=("transaction_id", "size"), detected=("detected", "mean")).round(3).to_string() + "\n```")
        check("Reference rules detect >= 95% of injected fraud", j.detected.mean() >= 0.95, f"{j.detected.mean():.1%}")
        check("Injected fraud is 0.2%-1.5% of transactions", 0.002 <= len(g) / len(tb) <= 0.015, f"{len(g) / len(tb):.2%}")
    # loans
    out(f"\nLoans by status: {lo.status.value_counts(normalize=True).round(3).to_dict()}")
    out(f"Loans by type: {lo.loan_type.value_counts().to_dict()}")
    bk = pd.cut(lo.days_overdue, [-1, 0, 30, 90, 10_000], labels=["current", "1-30", "31-90", "90+"])
    out(f"Overdue buckets (all loans): {bk.value_counts().to_dict()}")
    out(f"Delinquency rate (days_overdue > 0): {(lo.days_overdue > 0).mean():.2%}; repayment ratio (amount_repaid/principal) mean: {(lo.amount_repaid / lo.principal).mean():.3f}")
    check("Most loans are current or closed (>= 75%)", (lo.days_overdue == 0).mean() >= 0.75)
    check("Defaulted loans are a small share (1%-8%)", 0.01 <= (lo.status == "Defaulted").mean() <= 0.08)
    check("Every overdue bucket is populated", bk.value_counts().min() > 0)
    per_cust = ac.groupby("customer_id").size()
    out(f"Accounts per customer: mean {per_cust.mean():.2f}, max {per_cust.max()}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--batch", type=int, required=True)
    ap.add_argument("--data", default="data")
    a = ap.parse_args()
    data = Path(a.data)
    raw = load(data, range(1, a.batch + 1))
    raw["_dir"] = str(data)
    out(f"# Bank360 profiling report - batch {a.batch}\n")
    file_profile({k: v for k, v in raw.items() if k != "_dir"}, a.batch)
    c = clean({k: v for k, v in raw.items() if k != "_dir"})
    integrity(c, a.batch)
    distributions(c, raw, a.batch)
    out(f"\n## Result\n{'ALL HARD CHECKS PASSED' if not failures else 'FAILED: ' + ', '.join(failures)}")
    text = "\n".join(lines)
    (data / f"profiling_report_batch{a.batch}.md").write_text(text)
    print(text)
    raise SystemExit(1 if failures else 0)


if __name__ == "__main__":
    main()
