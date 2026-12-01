#!/usr/bin/env python3
"""
One pipeline cycle against Snowflake:  PUT files -> CALL SP_LOAD_RAW -> dbt build -> test report.

    python scripts/run_pipeline.py --batch 1
    python scripts/run_pipeline.py --batch 2
    python scripts/run_pipeline.py --batch 2 --skip-put --skip-load      # only re-run dbt

Needs: SnowSQL with a connection called 'bank360' in ~/.snowsql/config (or --connection NAME), dbt-snowflake,
and a dbt profile (copy dbt_bank360/profiles.yml.example to ~/.dbt/profiles.yml, set SNOWFLAKE_* env vars).

dbt build runs models, tests and snapshots together. When a test fails, dbt SKIPS every model downstream of it,
so the marts that depend on bad data are not rebuilt/published. This script prints the failures and exits 1.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DBT_DIR = ROOT / "dbt_bank360"


def sh(cmd, **kw):
    print("\n$", " ".join(str(c) for c in cmd))
    r = subprocess.run(cmd, **kw)
    if r.returncode != 0:
        sys.exit(f"command failed with exit code {r.returncode}")


def snowsql(conn, *args):
    return ["snowsql", "-c", conn, "-o", "exit_on_error=true", "-o", "friendly=false", *args]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--batch", type=int, required=True)
    ap.add_argument("--connection", default="bank360", help="SnowSQL connection name")
    ap.add_argument("--data-dir", default=str(ROOT / "data"))
    ap.add_argument("--skip-put", action="store_true")
    ap.add_argument("--skip-load", action="store_true")
    ap.add_argument("--skip-dbt", action="store_true")
    a = ap.parse_args()

    if not a.skip_put:
        sh(snowsql(a.connection, "-o", "variable_substitution=true", "-D", f"data_dir={Path(a.data_dir).as_posix()}",
                   "-D", f"batch={a.batch}", "-f", str(ROOT / "snowflake" / "05_put_files.sql")))
    if not a.skip_load:
        sh(snowsql(a.connection, "-q", "USE ROLE ROLE_ENGINEER; USE WAREHOUSE WH_BANK360; CALL BANK360.RAW.SP_LOAD_RAW();"))
        sh(snowsql(a.connection, "-q", "USE ROLE ROLE_ENGINEER; SELECT table_name, file_name, rows_loaded, rows_rejected, status "
                   "FROM BANK360.RAW.AUDIT_LOG WHERE run_id = (SELECT run_id FROM BANK360.RAW.AUDIT_LOG ORDER BY load_time DESC LIMIT 1) "
                   "ORDER BY table_name"))
    if a.skip_dbt:
        return
    if not (DBT_DIR / "dbt_packages").exists():
        sh(["dbt", "deps"], cwd=DBT_DIR)
    r = subprocess.run(["dbt", "build"], cwd=DBT_DIR)
    results = json.loads((DBT_DIR / "target" / "run_results.json").read_text())["results"]
    counts = {}
    for x in results:
        counts[x["status"]] = counts.get(x["status"], 0) + 1
    print("\n=== dbt build summary:", counts)
    bad = [x for x in results if x["status"] in ("error", "fail")]
    skipped = [x for x in results if x["status"] == "skipped"]
    for x in bad:
        print(f"  FAILED  {x['unique_id']}  ({x.get('failures', '')} rows)  {str(x.get('message', ''))[:200]}")
    if skipped:
        print(f"  {len(skipped)} nodes skipped because an upstream model/test failed (not published).")
    sys.exit(1 if (bad or r.returncode != 0) else 0)


if __name__ == "__main__":
    main()
