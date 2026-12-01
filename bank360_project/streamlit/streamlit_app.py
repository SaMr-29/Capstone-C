"""
Bank360 dashboard - Streamlit in Snowflake.
Reads only from BANK360.MARTS (dim_customers, dim_accounts, dim_branches, fct_transactions, fct_loans).

Create it in Snowsight: Projects > Streamlit > + Streamlit App
  database BANK360, schema MARTS, warehouse WH_BANK360, then paste this file (and environment.yml).
Pages: Customer 360 | Transaction analysis | Loan performance | Branch performance
Filters (sidebar): date range, branch, customer segment, transaction type.
"""
import pandas as pd
import streamlit as st
from snowflake.snowpark.context import get_active_session

st.set_page_config(page_title="Bank360", layout="wide")
session = get_active_session()
M = "BANK360.MARTS"          # marts schema


# ------------------------------------------------------------------ helpers
def run(sql, params=None):
    """Run a parameterised query and return a DataFrame with lower-case column names."""
    df = session.sql(sql, params=params or []).to_pandas()
    df.columns = [c.lower() for c in df.columns]
    return df


def in_clause(col, values):
    """('col in (?,?)', [values]) or ('1=1', []) when nothing is selected."""
    if not values:
        return "1=1", []
    return f"{col} in ({','.join(['?'] * len(values))})", list(values)


def money(x):
    x = 0 if pd.isna(x) else float(x)
    if abs(x) >= 1e7:
        return f"₹{x / 1e7:,.2f} Cr"
    if abs(x) >= 1e5:
        return f"₹{x / 1e5:,.2f} L"
    return f"₹{x:,.0f}"


@st.cache_data(show_spinner=False)
def filter_options():
    br = run(f"select branch_id, branch_name from {M}.dim_branches order by branch_name")
    rng = run(f"select min(transaction_date) as d0, max(transaction_date) as d1 from {M}.fct_transactions")
    seg = run(f"select distinct segment from {M}.dim_customers order by 1")["segment"].tolist()
    typ = run(f"select distinct transaction_type from {M}.fct_transactions order by 1")["transaction_type"].tolist()
    return br, rng.iloc[0]["d0"], rng.iloc[0]["d1"], seg, typ


branches, d_min, d_max, segments, txn_types = filter_options()
branch_label = dict(zip(branches.branch_id, branches.branch_name))

# ------------------------------------------------------------------ sidebar filters
st.sidebar.title("Bank360")
page = st.sidebar.radio("Page", ["Customer 360", "Transaction analysis", "Loan performance", "Branch performance"])
st.sidebar.markdown("---")
st.sidebar.subheader("Filters")
date_range = st.sidebar.date_input("Date range (transactions)", value=(d_min, d_max), min_value=d_min, max_value=d_max)
sel_branches = st.sidebar.multiselect("Branch", options=list(branch_label), format_func=lambda b: branch_label[b])
sel_segments = st.sidebar.multiselect("Customer segment", segments)
sel_types = st.sidebar.multiselect("Transaction type", txn_types)
if isinstance(date_range, (tuple, list)) and len(date_range) == 2:
    d_from, d_to = date_range
else:
    d_from = d_to = date_range[0] if isinstance(date_range, (tuple, list)) else date_range
d_from, d_to = str(d_from), str(d_to)


def txn_where():
    parts, params = ["transaction_date between cast(? as date) and cast(? as date)"], [d_from, d_to]
    for col, vals in (("branch_id", sel_branches), ("customer_segment", sel_segments), ("transaction_type", sel_types)):
        s, p = in_clause(col, vals)
        parts.append(s)
        params += p
    return " and ".join(parts), params


def seg_branch_where(seg_col="customer_segment", branch_col="branch_id"):
    parts, params = [], []
    for col, vals in ((branch_col, sel_branches), (seg_col, sel_segments)):
        s, p = in_clause(col, vals)
        parts.append(s)
        params += p
    return " and ".join(parts), params


# ------------------------------------------------------------------ pages
def page_customer_360():
    st.header("Customer 360")
    st.caption("Filters used here: branch (customer holds an account there) and customer segment.")
    where_seg, p_seg = in_clause("c.segment", sel_segments)
    where_br, p_br = in_clause("a.branch_id", sel_branches)
    base = (f"from {M}.dim_customers c where {where_seg} and exists "
            f"(select 1 from {M}.dim_accounts a where a.customer_id = c.customer_id and {where_br})")
    params = p_seg + p_br
    k = run(f"select count(*) as customers, sum(c.total_balance) as bal, avg(c.total_balance) as avg_bal, "
            f"sum(c.open_loans) as loans, sum(c.loan_outstanding) as loan_out, avg(c.products_held) as prods {base}", params).iloc[0]
    c1, c2, c3, c4, c5 = st.columns(5)
    c1.metric("Customers", f"{int(k.customers):,}")
    c2.metric("Total balances", money(k.bal))
    c3.metric("Avg balance / customer", money(k.avg_bal))
    c4.metric("Open loans", f"{int(0 if pd.isna(k.loans) else k.loans):,}")
    c5.metric("Avg products held", f"{0 if pd.isna(k.prods) else k.prods:.2f}")

    left, right = st.columns(2)
    with left:
        st.subheader("Customers by segment")
        d = run(f"select c.segment, count(*) as customers {base} group by c.segment order by 2 desc", params)
        st.bar_chart(d.set_index("segment")["customers"])
    with right:
        st.subheader("Customers by value segment")
        d = run(f"select c.value_segment, count(*) as customers {base} group by c.value_segment order by 2 desc", params)
        st.bar_chart(d.set_index("value_segment")["customers"])
    st.subheader("Balance by city (top 10)")
    d = run(f"select c.city, sum(c.total_balance) as total_balance {base} group by c.city order by 2 desc limit 10", params)
    st.bar_chart(d.set_index("city")["total_balance"])

    st.subheader("Look up a customer")
    top = run(f"select c.customer_id {base} order by c.total_balance desc limit 1", params)
    default_id = top.iloc[0]["customer_id"] if len(top) else "CUST000001"
    cid = st.text_input("Customer ID", value=default_id).strip().upper()
    prof = run(f"select * from {M}.dim_customers where customer_id = ?", [cid])
    if prof.empty:
        st.warning("No customer with that ID.")
        return
    st.dataframe(prof.T.rename(columns={0: "value"}).astype(str), use_container_width=True)
    t1, t2, t3 = st.tabs(["Accounts", "Loans", "Recent transactions"])
    with t1:
        st.dataframe(run(f"select account_id, account_type, balance, status, open_date, branch_name from {M}.dim_accounts "
                         f"where customer_id = ? order by open_date", [cid]), use_container_width=True)
    with t2:
        st.dataframe(run(f"select loan_id, loan_type, principal, amount_repaid, repayment_ratio, days_overdue, overdue_bucket, status "
                         f"from {M}.fct_loans where customer_id = ? order by disbursement_date", [cid]), use_container_width=True)
    with t3:
        st.dataframe(run(f"select transaction_id, transaction_ts, transaction_type, channel, amount, risk_level from {M}.fct_transactions "
                         f"where customer_id = ? order by transaction_ts desc limit 20", [cid]), use_container_width=True)


def page_transactions():
    st.header("Transaction analysis")
    w, p = txn_where()
    k = run(f"select count(*) as n, coalesce(sum(amount), 0) as val, coalesce(avg(amount), 0) as avg_amt, "
            f"coalesce(sum(case when risk_level <> 'Low' then 1 else 0 end), 0) as flagged, "
            f"coalesce(sum(case when risk_level = 'High' then 1 else 0 end), 0) as high "
            f"from {M}.fct_transactions where {w}", p).iloc[0]
    n = int(k.n)
    c1, c2, c3, c4, c5 = st.columns(5)
    c1.metric("Transactions", f"{n:,}")
    c2.metric("Total value", money(k.val))
    c3.metric("Avg amount", money(k.avg_amt))
    c4.metric("Flagged (Medium + High)", f"{int(k.flagged):,}", f"{(k.flagged / n * 100 if n else 0):.2f}% of txns", delta_color="off")
    c5.metric("High risk", f"{int(k.high):,}")
    if n == 0:
        st.info("No transactions match the filters.")
        return

    st.subheader("Monthly volume and value")
    m = run(f"select transaction_month, transaction_type, count(*) as txns, sum(amount) as value "
            f"from {M}.fct_transactions where {w} group by 1, 2 order by 1", p)
    m["transaction_month"] = pd.to_datetime(m["transaction_month"])
    a, b = st.columns(2)
    with a:
        st.caption("Number of transactions by type")
        st.bar_chart(m.pivot(index="transaction_month", columns="transaction_type", values="txns").fillna(0))
    with b:
        st.caption("Value (INR) by type")
        st.line_chart(m.pivot(index="transaction_month", columns="transaction_type", values="value").fillna(0))

    a, b = st.columns(2)
    with a:
        st.subheader("Channel mix")
        d = run(f"select channel, count(*) as txns from {M}.fct_transactions where {w} group by 1 order by 2 desc", p)
        st.bar_chart(d.set_index("channel")["txns"])
    with b:
        st.subheader("Transactions by hour of day")
        d = run(f"select transaction_hour, count(*) as txns from {M}.fct_transactions where {w} group by 1 order by 1", p)
        st.bar_chart(d.set_index("transaction_hour")["txns"])

    st.subheader("Fraud indicators")
    f = run(f"select sum(case when flag_amount_spike then 1 else 0 end) as amount_spike, "
            f"sum(case when flag_very_large then 1 else 0 end) as very_large, "
            f"sum(case when flag_burst then 1 else 0 end) as burst, "
            f"sum(case when flag_odd_hour then 1 else 0 end) as odd_hour from {M}.fct_transactions where {w}", p).iloc[0]
    a, b = st.columns(2)
    with a:
        st.caption("Transactions per rule")
        st.bar_chart(pd.Series({"Amount spike": f.amount_spike, "Very large": f.very_large, "Burst": f.burst, "Odd hour": f.odd_hour}))
    with b:
        st.caption("Risk level")
        d = run(f"select risk_level, count(*) as txns from {M}.fct_transactions where {w} group by 1 order by 2 desc", p)
        st.bar_chart(d.set_index("risk_level")["txns"])
    st.caption("Highest-risk transactions in the current selection")
    st.dataframe(run(f"select transaction_id, transaction_ts, account_id, transaction_type, channel, amount, flag_count, risk_level, "
                     f"flag_amount_spike, flag_very_large, flag_burst, flag_odd_hour from {M}.fct_transactions where {w} and risk_level <> 'Low' "
                     f"order by flag_count desc, amount desc limit 100", p), use_container_width=True)


def page_loans():
    st.header("Loan performance")
    st.caption("Filters used here: branch and customer segment. Date range and transaction type apply to transactions only.")
    w, p = seg_branch_where()
    k = run(f"select count(*) as loans, "
            f"sum(case when status <> 'Closed' then 1 else 0 end) as open_loans, "
            f"coalesce(sum(case when status <> 'Closed' then outstanding_principal else 0 end), 0) as outstanding, "
            f"sum(case when status <> 'Closed' and delinquency_flag then 1 else 0 end) as delinquent, "
            f"sum(case when is_defaulted then 1 else 0 end) as defaulted, "
            f"coalesce(avg(repayment_ratio), 0) as ratio from {M}.fct_loans where {w}", p).iloc[0]
    open_loans = 0 if pd.isna(k.open_loans) else int(k.open_loans)
    delinquent = 0 if pd.isna(k.delinquent) else int(k.delinquent)
    c1, c2, c3, c4, c5 = st.columns(5)
    c1.metric("Loans", f"{int(k.loans):,}")
    c2.metric("Open loans", f"{open_loans:,}")
    c3.metric("Outstanding principal", money(k.outstanding))
    c4.metric("Delinquency rate (open loans)", f"{(delinquent / open_loans * 100 if open_loans else 0):.1f}%")
    c5.metric("Avg repayment ratio", f"{k.ratio:.2%}")
    if int(k.loans) == 0:
        st.info("No loans match the filters.")
        return

    a, b = st.columns(2)
    with a:
        st.subheader("Overdue buckets (days)")
        d = run(f"select overdue_bucket, count(*) as loans from {M}.fct_loans where {w} and status <> 'Closed' group by 1", p)
        order = ["current", "1-30", "31-90", "90+"]
        d["o"] = d.overdue_bucket.map({v: i for i, v in enumerate(order)})
        st.bar_chart(d.sort_values("o").set_index("overdue_bucket")["loans"])
    with b:
        st.subheader("Loans by status")
        d = run(f"select status, count(*) as loans from {M}.fct_loans where {w} group by 1 order by 2 desc", p)
        st.bar_chart(d.set_index("status")["loans"])
    st.subheader("Delinquency by loan type")
    d = run(f"select loan_type, count(*) as open_loans, "
            f"sum(case when delinquency_flag then 1 else 0 end) as delinquent_loans, "
            f"avg(repayment_ratio) as avg_repayment_ratio, sum(outstanding_principal) as outstanding from {M}.fct_loans "
            f"where {w} and status <> 'Closed' group by 1 order by 5 desc", p)
    d["delinquency_rate"] = (d.delinquent_loans / d.open_loans).round(4)
    st.dataframe(d, use_container_width=True)
    st.subheader("Most overdue loans")
    st.dataframe(run(f"select loan_id, customer_id, branch_id, loan_type, principal, outstanding_principal, days_overdue, overdue_bucket, status "
                     f"from {M}.fct_loans where {w} and days_overdue > 0 order by days_overdue desc limit 50", p), use_container_width=True)


def page_branches():
    st.header("Branch performance")
    st.caption("Filters used here: branch, customer segment (deposits, transactions, loans) and date range (transactions).")
    wa, pa = seg_branch_where("customer_segment", "branch_id")
    dep = run(f"select branch_id, count(*) as accounts, sum(case when status <> 'Closed' then balance else 0 end) as deposits "
              f"from {M}.dim_accounts where {wa} group by 1", pa)
    wt, pt = txn_where()
    trx = run(f"select branch_id, count(*) as txn_volume, sum(amount) as txn_value from {M}.fct_transactions where {wt} group by 1", pt)
    wl, pl = seg_branch_where("customer_segment", "branch_id")
    lon = run(f"select branch_id, sum(case when status <> 'Closed' then 1 else 0 end) as open_loans, "
              f"sum(case when status <> 'Closed' then outstanding_principal else 0 end) as loan_portfolio, "
              f"sum(case when status <> 'Closed' and delinquency_flag then 1 else 0 end) as delinquent "
              f"from {M}.fct_loans where {wl} group by 1", pl)
    df = branches.merge(dep, on="branch_id", how="left").merge(trx, on="branch_id", how="left").merge(lon, on="branch_id", how="left").fillna(0)
    if sel_branches:
        df = df[df.branch_id.isin(sel_branches)]
    df["delinquency_rate"] = (df.delinquent / df.open_loans.where(df.open_loans > 0)).fillna(0).round(4)
    c1, c2, c3, c4 = st.columns(4)
    c1.metric("Branches", f"{len(df):,}")
    c2.metric("Total deposits", money(df.deposits.sum()))
    c3.metric("Transactions", f"{int(df.txn_volume.sum()):,}")
    c4.metric("Loan portfolio", money(df.loan_portfolio.sum()))
    a, b = st.columns(2)
    with a:
        st.subheader("Deposits by branch")
        st.bar_chart(df.set_index("branch_name")["deposits"])
    with b:
        st.subheader("Transaction volume by branch")
        st.bar_chart(df.set_index("branch_name")["txn_volume"])
    a, b = st.columns(2)
    with a:
        st.subheader("Loan portfolio by branch")
        st.bar_chart(df.set_index("branch_name")["loan_portfolio"])
    with b:
        st.subheader("Delinquency rate by branch")
        st.bar_chart(df.set_index("branch_name")["delinquency_rate"])
    st.dataframe(df.sort_values("deposits", ascending=False)[
        ["branch_id", "branch_name", "accounts", "deposits", "txn_volume", "txn_value", "open_loans", "loan_portfolio", "delinquent", "delinquency_rate"]],
        use_container_width=True)


{"Customer 360": page_customer_360, "Transaction analysis": page_transactions,
 "Loan performance": page_loans, "Branch performance": page_branches}[page]()
