"""Export the marts the dashboard reads to docs/data.json.

Run after `dbt build`: python scripts/export_dashboard.py
The dashboard itself is docs/index.html, served by GitHub Pages.
"""

import json
from datetime import date, datetime
from decimal import Decimal
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
con = duckdb.connect(str(ROOT / "crm_migration_merge.duckdb"), read_only=True)


def rows(sql):
    cur = con.execute(sql)
    cols = [d[0] for d in cur.description]
    return [dict(zip(cols, r)) for r in cur.fetchall()]


def clean(value):
    if isinstance(value, (date, datetime)):
        return value.isoformat()[:10]
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, float):
        return round(value, 4)
    return value


def tidy(obj):
    if isinstance(obj, list):
        return [tidy(v) for v in obj]
    if isinstance(obj, dict):
        return {k: tidy(v) for k, v in obj.items()}
    return clean(obj)


data = {
    "audit": rows("select * from main.migration_audit order by entity"),
    "sources": rows("""
        select 'accounts' as entity, record_source, match_method, count(*) as records from main.merged_accounts group by all
        union all
        select 'contacts', record_source, match_method, count(*) from main.merged_contacts group by all
        union all
        select 'memberships', record_source, 'none', count(*) from main.merged_memberships group by all
        order by 1, 2, 3
    """),
    "totals": rows("""
        select 'account' as entity, count(*) as records, count_if(is_active) as active_records from main.merged_accounts
        union all
        select 'contact', count(*), count_if(is_active) from main.merged_contacts
        order by 1
    """),
    "review": rows("""
        select merged_account_id, entity, reason, account_name, stamped_legacy_id
        from main.migration_review_queue
        order by reason, account_name, merged_account_id
    """),
    "issues": rows("""
        select
            quality.merged_record_id, quality.entity, quality.issue, quality.record_name,
            quality.record_source, quality.is_active, accounts.account_name
        from main.merged_data_quality as quality
        left join main.merged_accounts as accounts
            on accounts.merged_account_id = quality.merged_account_id
        order by quality.entity, quality.issue, accounts.account_name, quality.record_name, quality.merged_record_id
    """),
}

out = ROOT / "docs" / "data.json"
out.parent.mkdir(exist_ok=True)
out.write_text(json.dumps(tidy(data), separators=(",", ":"), sort_keys=True))
print(f"wrote {out.relative_to(ROOT)} ({out.stat().st_size // 1024} KB)")
