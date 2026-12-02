import pandas as pd
import streamlit as st
from snowflake.snowpark import functions as F
from snowflake.snowpark.context import get_active_session

st.set_page_config(
    page_title="Bank360 Analytics",
    page_icon="🏦",
    layout="wide",
)

session = get_active_session()

DB_SCHEMA = "BANK360.MARTS"


def format_inr(value: float) -> str:
    """Format numeric INR values compactly for KPI cards."""
    if value is None or pd.isna(value):
        return "₹0"
    if abs(value) >= 1e7:
        return f"₹{value / 1e7:,.2f} Cr"
    if abs(value) >= 1e5:
        return f"₹{value / 1e5:,.2f} L"
    return f"₹{value:,.0f}"


@st.cache_data(ttl=300)
def load_filter_options():
    branches_df = (
        session.table(f"{DB_SCHEMA}.DIM_BRANCHES")
        .select("BRANCH_ID", "BRANCH_NAME", "CITY")
        .order_by("BRANCH_NAME")
        .to_pandas()
    )
    date_bounds = (
        session.table(f"{DB_SCHEMA}.FCT_TRANSACTIONS")
        .agg(
            F.min("TRANSACTION_DATE").alias("MIN_DATE"),
            F.max("TRANSACTION_DATE").alias("MAX_DATE"),
        )
        .to_pandas()
    )
    return branches_df, date_bounds


def filter_transactions(start_date, end_date, branches, segments, txn_types):
    df = session.table(f"{DB_SCHEMA}.FCT_TRANSACTIONS")
    df = df.filter(F.col("TRANSACTION_DATE").between(start_date, end_date))
    if branches:
        df = df.filter(F.col("BRANCH_NAME").isin(branches))
    if segments:
        df = df.filter(F.col("CUSTOMER_SEGMENT").isin(segments))
    if txn_types:
        df = df.filter(F.col("TRANSACTION_TYPE").isin(txn_types))
    return df


# -----------------------------------------------------------------------------
# Sidebar Navigation & Global Filters
# -----------------------------------------------------------------------------
st.sidebar.title("🏦 Bank360 Analytics")
page = st.sidebar.radio(
    "Dashboard Page",
    [
        "Customer 360",
        "Transaction Analysis",
        "Loan Performance",
        "Branch Performance",
    ],
)

branches_df, date_bounds = load_filter_options()
min_dt = pd.to_datetime(date_bounds.loc[0, "MIN_DATE"]).date()
max_dt = pd.to_datetime(date_bounds.loc[0, "MAX_DATE"]).date()

st.sidebar.markdown("---")
st.sidebar.subheader("Filters")

date_range = st.sidebar.date_input(
    "Transaction Date Range",
    value=(min_dt, max_dt),
    min_value=min_dt,
    max_value=max_dt,
)
if isinstance(date_range, tuple) and len(date_range) == 2:
    start_date, end_date = date_range
else:
    start_date, end_date = min_dt, max_dt

all_branches = branches_df["BRANCH_NAME"].tolist()
selected_branches = st.sidebar.multiselect(
    "Branch",
    options=all_branches,
    default=all_branches,
)

all_segments = ["Retail", "Premium", "Business"]
selected_segments = st.sidebar.multiselect(
    "Customer Segment",
    options=all_segments,
    default=all_segments,
)

all_txn_types = ["Deposit", "Withdrawal", "Transfer"]
selected_txn_types = st.sidebar.multiselect(
    "Transaction Type",
    options=all_txn_types,
    default=all_txn_types,
)

# -----------------------------------------------------------------------------
# Page 1: Customer 360
# -----------------------------------------------------------------------------
if page == "Customer 360":
    st.title("Customer 360 View")
    st.caption("Demographics, account balances, product holdings, loans, and activity")

    cust_sp = session.table(f"{DB_SCHEMA}.DIM_CUSTOMERS")
    if selected_segments:
        cust_sp = cust_sp.filter(F.col("SEGMENT").isin(selected_segments))

    if selected_branches and len(selected_branches) < len(all_branches):
        acct_cust_ids = (
            session.table(f"{DB_SCHEMA}.DIM_ACCOUNTS")
            .filter(F.col("BRANCH_NAME").isin(selected_branches))
            .select("CUSTOMER_ID")
            .distinct()
        )
        cust_sp = cust_sp.join(acct_cust_ids, "CUSTOMER_ID", "inner")

    cust_df = cust_sp.to_pandas()

    c1, c2, c3, c4 = st.columns(4)
    c1.metric("Customers", f"{len(cust_df):,}")
    c2.metric("Total Balances", format_inr(cust_df["TOTAL_BALANCE"].sum()))
    c3.metric("Avg Customer Balance", format_inr(cust_df["TOTAL_BALANCE"].mean()))
    c4.metric("Avg Products Held", f"{cust_df['NUM_PRODUCTS_HELD'].mean():.2f}")

    col_left, col_right = st.columns(2)
    with col_left:
        st.subheader("Customers by Segment")
        seg_summary = (
            cust_df.groupby("SEGMENT", as_index=False)
            .agg(CUSTOMERS=("CUSTOMER_ID", "count"), TOTAL_BALANCE=("TOTAL_BALANCE", "sum"))
        )
        st.bar_chart(seg_summary.set_index("SEGMENT")["CUSTOMERS"])

    with col_right:
        st.subheader("Customers by Value Segment (CLV Proxy)")
        val_summary = (
            cust_df.groupby("VALUE_SEGMENT", as_index=False)
            .agg(CUSTOMERS=("CUSTOMER_ID", "count"), TOTAL_BALANCE=("TOTAL_BALANCE", "sum"))
        )
        st.bar_chart(val_summary.set_index("VALUE_SEGMENT")["CUSTOMERS"])

    st.subheader("Individual Customer 360 Lookup")
    sample_ids = cust_df["CUSTOMER_ID"].sort_values().head(500).tolist()
    lookup_id = st.selectbox("Select Customer ID (or type to search)", options=sample_ids)

    if lookup_id:
        profile = cust_df[cust_df["CUSTOMER_ID"] == lookup_id].iloc[0]
        p1, p2, p3, p4 = st.columns(4)
        p1.metric("Name", profile["CUSTOMER_NAME"])
        p2.metric("Segment / City", f"{profile['SEGMENT']} | {profile['CITY']}")
        p3.metric("Total Balance", format_inr(profile["TOTAL_BALANCE"]))
        p4.metric("Txns / Month", f"{profile['TRANSACTIONS_PER_MONTH']:.2f}")

        tab_acct, tab_loan, tab_txn = st.tabs(["Accounts", "Loans", "Recent Transactions"])
        with tab_acct:
            accts = (
                session.table(f"{DB_SCHEMA}.DIM_ACCOUNTS")
                .filter(F.col("CUSTOMER_ID") == lookup_id)
                .to_pandas()
            )
            st.dataframe(accts, use_container_width=True)
        with tab_loan:
            loans = (
                session.table(f"{DB_SCHEMA}.FCT_LOANS")
                .filter(F.col("CUSTOMER_ID") == lookup_id)
                .to_pandas()
            )
            st.dataframe(loans, use_container_width=True)
        with tab_txn:
            txns = (
                filter_transactions(start_date, end_date, selected_branches, selected_segments, selected_txn_types)
                .filter(F.col("CUSTOMER_ID") == lookup_id)
                .order_by(F.col("TRANSACTION_TIMESTAMP").desc())
                .limit(50)
                .to_pandas()
            )
            st.dataframe(txns, use_container_width=True)

# -----------------------------------------------------------------------------
# Page 2: Transaction Analysis
# -----------------------------------------------------------------------------
elif page == "Transaction Analysis":
    st.title("Transaction Analysis & Fraud Indicators")
    st.caption("Volume and value trends by type, channel, month, and rule-based risk flags")

    tx_sp = filter_transactions(
        start_date, end_date, selected_branches, selected_segments, selected_txn_types
    )

    kpis = (
        tx_sp.agg(
            F.count("TRANSACTION_ID").alias("TXN_COUNT"),
            F.coalesce(F.sum("AMOUNT"), F.lit(0)).alias("TXN_VALUE"),
            F.sum(F.iff(F.col("IS_FLAGGED"), 1, 0)).alias("FLAGGED_COUNT"),
            F.sum(F.iff(F.col("RISK_LEVEL") == "High", 1, 0)).alias("HIGH_RISK_COUNT"),
        )
        .to_pandas()
        .iloc[0]
    )

    c1, c2, c3, c4 = st.columns(4)
    c1.metric("Transaction Volume", f"{int(kpis['TXN_COUNT']):,}")
    c2.metric("Transaction Value", format_inr(float(kpis["TXN_VALUE"])))
    c3.metric("Flagged Transactions", f"{int(kpis['FLAGGED_COUNT']):,}")
    c4.metric("High-Risk Alerts", f"{int(kpis['HIGH_RISK_COUNT']):,}")

    monthly_df = (
        tx_sp.group_by("TRANSACTION_MONTH")
        .agg(
            F.count("TRANSACTION_ID").alias("VOLUME"),
            F.sum("AMOUNT").alias("VALUE"),
        )
        .order_by("TRANSACTION_MONTH")
        .to_pandas()
    )

    col_m1, col_m2 = st.columns(2)
    with col_m1:
        st.subheader("Monthly Transaction Volume")
        if not monthly_df.empty:
            st.line_chart(monthly_df.set_index("TRANSACTION_MONTH")["VOLUME"])
    with col_m2:
        st.subheader("Monthly Transaction Value (INR)")
        if not monthly_df.empty:
            st.line_chart(monthly_df.set_index("TRANSACTION_MONTH")["VALUE"])

    col_t, col_c = st.columns(2)
    with col_t:
        st.subheader("By Transaction Type")
        type_df = (
            tx_sp.group_by("TRANSACTION_TYPE")
            .agg(F.count("TRANSACTION_ID").alias("VOLUME"), F.sum("AMOUNT").alias("VALUE"))
            .to_pandas()
        )
        st.dataframe(type_df, use_container_width=True)
    with col_c:
        st.subheader("By Channel")
        chan_df = (
            tx_sp.group_by("CHANNEL")
            .agg(F.count("TRANSACTION_ID").alias("VOLUME"), F.sum("AMOUNT").alias("VALUE"))
            .to_pandas()
        )
        st.bar_chart(chan_df.set_index("CHANNEL")["VOLUME"])

    st.subheader("Fraud Rule Breakdown & High/Medium Risk Alerts")
    risk_summary = (
        tx_sp.group_by("RISK_LEVEL")
        .agg(
            F.count("TRANSACTION_ID").alias("TRANSACTIONS"),
            F.sum("AMOUNT").alias("TOTAL_AMOUNT"),
            F.sum(F.iff(F.col("IS_AMOUNT_SPIKE"), 1, 0)).alias("SPIKE_FLAGS"),
            F.sum(F.iff(F.col("IS_VERY_LARGE_AMOUNT"), 1, 0)).alias("LARGE_AMT_FLAGS"),
            F.sum(F.iff(F.col("IS_BURST_ACTIVITY"), 1, 0)).alias("BURST_FLAGS"),
            F.sum(F.iff(F.col("IS_ODD_HOUR"), 1, 0)).alias("ODD_HOUR_FLAGS"),
        )
        .to_pandas()
    )
    st.dataframe(risk_summary, use_container_width=True)

    flagged_sample = (
        tx_sp.filter(F.col("RISK_LEVEL").isin(["High", "Medium"]))
        .select(
            "TRANSACTION_ID",
            "ACCOUNT_ID",
            "CUSTOMER_ID",
            "CUSTOMER_SEGMENT",
            "BRANCH_NAME",
            "TRANSACTION_TYPE",
            "CHANNEL",
            "AMOUNT",
            "TRANSACTION_TIMESTAMP",
            "RISK_LEVEL",
            "RISK_REASONS",
        )
        .order_by(F.col("FRAUD_FLAG_COUNT").desc(), F.col("AMOUNT").desc())
        .limit(100)
        .to_pandas()
    )
    st.dataframe(flagged_sample, use_container_width=True)

# -----------------------------------------------------------------------------
# Page 3: Loan Performance
# -----------------------------------------------------------------------------
elif page == "Loan Performance":
    st.title("Loan Performance & Delinquency")
    st.caption("Repayment ratio, overdue aging buckets, and portfolio risk")

    loan_sp = session.table(f"{DB_SCHEMA}.FCT_LOANS")
    if selected_branches:
        loan_sp = loan_sp.filter(F.col("BRANCH_NAME").isin(selected_branches))
    if selected_segments:
        loan_sp = loan_sp.filter(F.col("CUSTOMER_SEGMENT").isin(selected_segments))

    loan_df = loan_sp.to_pandas()

    total_loans = len(loan_df)
    delinq_rate = (loan_df["IS_DELINQUENT"].mean() * 100) if total_loans else 0.0
    avg_repay = (loan_df["REPAYMENT_RATIO"].mean() * 100) if total_loans else 0.0

    c1, c2, c3, c4 = st.columns(4)
    c1.metric("Total Loans", f"{total_loans:,}")
    c2.metric("Total Principal", format_inr(loan_df["PRINCIPAL"].sum()))
    c3.metric("Avg Repayment Ratio", f"{avg_repay:.1f}%")
    c4.metric("Delinquency Rate", f"{delinq_rate:.2f}%")

    col_b1, col_b2 = st.columns(2)
    with col_b1:
        st.subheader("Loans by Overdue Bucket")
        bucket_df = (
            loan_df.groupby("OVERDUE_BUCKET", as_index=False)
            .agg(LOANS=("LOAN_ID", "count"), OUTSTANDING=("OUTSTANDING_PRINCIPAL", "sum"))
        )
        st.bar_chart(bucket_df.set_index("OVERDUE_BUCKET")["LOANS"])

    with col_b2:
        st.subheader("Loans by Status")
        status_df = (
            loan_df.groupby("STATUS", as_index=False)
            .agg(LOANS=("LOAN_ID", "count"), PRINCIPAL=("PRINCIPAL", "sum"))
        )
        st.bar_chart(status_df.set_index("STATUS")["LOANS"])

    st.subheader("Loan Performance by Product Type")
    ltype_df = (
        loan_df.groupby("LOAN_TYPE", as_index=False)
        .agg(
            LOANS=("LOAN_ID", "count"),
            TOTAL_PRINCIPAL=("PRINCIPAL", "sum"),
            OUTSTANDING_PRINCIPAL=("OUTSTANDING_PRINCIPAL", "sum"),
            AVG_REPAYMENT_RATIO=("REPAYMENT_RATIO", "mean"),
            DELINQUENT_LOANS=("IS_DELINQUENT", "sum"),
        )
    )
    st.dataframe(ltype_df, use_container_width=True)

# -----------------------------------------------------------------------------
# Page 4: Branch Performance
# -----------------------------------------------------------------------------
elif page == "Branch Performance":
    st.title("Branch Performance")
    st.caption("Deposits, transaction volume, loan portfolio, and delinquency rate by branch")

    branch_sp = session.table(f"{DB_SCHEMA}.DIM_BRANCHES")
    if selected_branches:
        branch_sp = branch_sp.filter(F.col("BRANCH_NAME").isin(selected_branches))
    branch_df = branch_sp.to_pandas()

    c1, c2, c3, c4 = st.columns(4)
    c1.metric("Branches", f"{len(branch_df):,}")
    c2.metric("Total Deposits Balance", format_inr(branch_df["TOTAL_DEPOSITS_BALANCE"].sum()))
    c3.metric("Total Txn Volume", f"{int(branch_df['TRANSACTION_VOLUME'].sum()):,}")
    c4.metric("Loan Portfolio Principal", format_inr(branch_df["LOAN_PORTFOLIO_PRINCIPAL"].sum()))

    col_br1, col_br2 = st.columns(2)
    with col_br1:
        st.subheader("Deposits Balance by Branch")
        st.bar_chart(branch_df.set_index("BRANCH_NAME")["TOTAL_DEPOSITS_BALANCE"])
    with col_br2:
        st.subheader("Loan Portfolio Principal by Branch")
        st.bar_chart(branch_df.set_index("BRANCH_NAME")["LOAN_PORTFOLIO_PRINCIPAL"])

    st.subheader("Branch Scorecard")
    scorecard_cols = [
        "BRANCH_ID",
        "BRANCH_NAME",
        "CITY",
        "MANAGER_NAME",
        "TOTAL_ACCOUNTS",
        "ACTIVE_ACCOUNTS",
        "TOTAL_DEPOSITS_BALANCE",
        "TRANSACTION_VOLUME",
        "TRANSACTION_VALUE",
        "HIGH_RISK_TRANSACTIONS",
        "TOTAL_LOANS",
        "LOAN_PORTFOLIO_PRINCIPAL",
        "DELINQUENCY_RATE",
    ]
    st.dataframe(branch_df[scorecard_cols].sort_values("TOTAL_DEPOSITS_BALANCE", ascending=False), use_container_width=True)
