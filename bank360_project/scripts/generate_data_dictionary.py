#!/usr/bin/env python3
"""Builds docs/data_dictionary.md from the dbt YAML files (so documentation and models cannot drift apart)."""
from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parent.parent
DBT = ROOT / "dbt_bank360"
LAYERS = [("staging", "Staging (schema STAGING)"), ("intermediate", "Intermediate (schema INTERMEDIATE)"), ("marts", "Marts (schema MARTS)")]


def tests_of(col):
    out = []
    for t in col.get("data_tests", []) or []:
        out.append(t if isinstance(t, str) else next(iter(t)).replace("dbt_utils.", ""))
    return ", ".join(out)


RAW = """## RAW layer (schema RAW) - loaded as-is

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
"""


def main():
    lines = ["# Data dictionary", "", "Generated from the dbt YAML files by `scripts/generate_data_dictionary.py`. "
             "Currency is INR. Test names are the dbt tests applied to the column.", "", RAW]
    for folder, title in LAYERS:
        lines += [f"## {title}", ""]
        for f in sorted((DBT / "models" / folder).glob("*.yml")):
            if f.name == "sources.yml":
                continue
            for m in yaml.safe_load(f.read_text()).get("models", []):
                lines += [f"### {m['name']}", "", m.get("description", ""), "", "| Column | Description | Tests |", "|---|---|---|"]
                for c in m.get("columns", []):
                    lines.append(f"| `{c['name']}` | {c.get('description', '')} | {tests_of(c)} |")
                lines.append("")
    lines += ["## Snapshots (schema MARTS)", ""]
    for s in yaml.safe_load((DBT / "snapshots" / "snapshots.yml").read_text())["snapshots"]:
        lines += [f"### {s['name']}", "", s["description"], "", "Columns: all selected source columns plus `dbt_scd_id`, "
                  "`dbt_updated_at`, `dbt_valid_from`, `dbt_valid_to`.", ""]
    lines += ["## Custom business-rule tests (`dbt_bank360/tests/`)", "",
              "| Test | Rule |", "|---|---|",
              "| assert_loan_status_matches_days_overdue | Active/Closed = 0 days overdue; Overdue = 1-180; Defaulted > 180 |",
              "| assert_closed_accounts_have_zero_balance | A Closed account has balance 0 |",
              "| assert_no_transaction_before_account_open | Transaction date >= account open date |",
              "| assert_closed_loans_fully_repaid | Closed loan: amount_repaid = principal; no loan repaid above principal |",
              "| assert_high_risk_has_supporting_flags | High risk needs a burst or >= 2 flags; Low risk has no flags |", ""]
    out = ROOT / "docs" / "data_dictionary.md"
    out.write_text("\n".join(lines))
    print("wrote", out, f"({len(lines)} lines)")


if __name__ == "__main__":
    main()
