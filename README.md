# CRM migration merge in dbt

A dbt project that merges two CRMs during a migration into one clean set of tables: every
organization, person and membership cycle exactly once, with one id convention and every
foreign key pointing at the right merged record.

The new CRM wins wherever a match exists, and legacy records that were never migrated are kept. An
audit model accounts for every source row, and a test fails the build if the counts don't reconcile.

The [audit dashboard](https://tunderockson.github.io/crm-migration-merge/) shows where every record went,
what's left to clean up, and the links a person still needs to settle.

This is a rebuild on synthetic data of a pattern I used on a real Dynamics 365 to Salesforce
migration. The [case study](https://tunderockson.github.io/crm-migration/) covers how that
migration was loaded and merged, and what I'd do differently.

[![Migration audit dashboard](docs/dashboard.png)](https://tunderockson.github.io/crm-migration-merge/)

The data is synthetic. Company A is a made-up professional association that moved to a new CRM in two
waves in 2025, with 1,200 organizations in the old system, 889 in the new one, about 7,000 contact records
and 11,700 membership records between them. A seeded script writes both systems' exports, so every number
here can be rebuilt. 46 dbt tests cover keys, foreign keys and one-to-one matching, and a reconciliation
test fails the build if a single source row goes missing.

The matching rules are in `models/intermediate/int_account_matches.sql`, the id translation in
`int_account_id_map.sql` next to it, and the reconciliation in `models/marts/migration_audit.sql`.

What it uses:

* dbt Core on DuckDB, with staging, intermediate and mart layers, a custom generic test and singular
  reconciliation tests
* SQL window functions to pick a surviving record, anti-joins, id mapping, and matching rules that only
  fire when exactly one candidate fits
* Python (numpy, pandas, pyarrow) to generate both CRMs' exports
* Vega-Lite for the dashboard on GitHub Pages, and GitHub Actions for CI

## What goes wrong in this migration

I planted each of these in the synthetic exports:

| Problem | How it's handled |
|---|---|
| Inactive organizations and their people were never migrated | Kept from legacy with a `LEG-` id |
| Some organizations were migrated twice | Collapsed onto the earliest record; the count is kept |
| Some migrated records carry a mistyped legacy id | Matched on name and country, only when exactly one candidate fits both ways |
| People migrated before their organization sit on a holding account | Moved back to their organization through their legacy record |
| People left out of the migration signed up again with the same email | Matched by email within the same merged organization, only when unique |
| The same person entered twice in the new CRM | Collapsed by email within the organization |
| Legacy records edited after they moved | The new CRM's value wins, and the record goes on a review list |
| Old membership history stayed in legacy | Legacy cycles fill in history; a cycle that also exists in the new CRM is dropped |
| Gaps and hand-entered duplicates | Flagged in `merged_data_quality` for clean-up, never merged automatically |

If a rule can't pick one record safely, it leaves the link alone. In this dataset two different legacy
organizations share a name and country, so one mistyped link stays unmatched and goes to
`migration_review_queue` for a person to settle.

## Models

```mermaid
flowchart LR
  la[(legacy CRM)] --> sl[stg_legacy__*]
  na[(new CRM)] --> sn[stg_new__*]
  sn --> surv[int_account_survivors]
  sl --> am[int_account_matches]
  surv --> am
  am --> map[int_account_id_map]
  surv --> map
  map --> cm[int_contact_matches]
  map --> acc[merged_accounts]
  map --> con[merged_contacts]
  cm --> con
  map --> mem[merged_memberships]
  acc --> audit[migration_audit]
  con --> audit
  mem --> audit
  acc --> review[migration_review_queue]
  acc --> dq[merged_data_quality]
  con --> dq
```

**int_account_survivors** collapses organizations the new CRM holds twice onto one survivor.

**int_account_matches** pairs each legacy organization with the new record it became: by the
legacy id stamped on the new record first, then by name and country for links that point nowhere.

**int_account_id_map** translates any account id from either system into its merged id. Every
foreign key in the marts goes through it, so a contact or membership can never point at an id in
the wrong convention.

**int_contact_matches** pairs legacy people with new ones, by legacy id first, then by email.

**merged_accounts**, **merged_contacts** and **merged_memberships** are the merged tables. Merged
ids are the new CRM's id when the record exists there, else the legacy id prefixed `LEG-`. Each
row says where it came from (`both`, `new_only` or `legacy_only`) and how it was matched.

**migration_audit** shows where every source record went:

| Entity | Legacy | New | Matched by id | Matched by fallback | Duplicates collapsed | Legacy overlaps dropped | Legacy kept | Merged |
|---|---|---|---|---|---|---|---|---|
| accounts | 1,200 | 889 | 731 | 9 | 8 | 0 | 460 | 1,341 |
| contacts | 4,298 | 2,722 | 2,316 | 106 | 3 | 0 | 1,876 | 4,595 |
| memberships | 9,600 | 2,072 | 741 | 0 | 0 | 31 | 8,828 | 10,900 |

**migration_review_queue** lists what a person should check: links the rules declined to guess
on, and records edited in legacy after they had moved.

**merged_data_quality** lists what's left to clean up in the merged records: organizations with no
country, contacts or history, people with no email, job title or real name, and records that look
entered twice (the same name and country, or the same person on an account under a different email).

`scripts/export_dashboard.py` writes the audit, the review queue and the clean-up list to
`docs/data.json`, and `docs/index.html` draws them. CI fails if the committed data is stale.

## Tests

* every merged id is unique, and every foreign key resolves to a merged account
* no source record feeds two merged records, in either system
* no person is left on the migration holding account
* no organization has two membership cycles starting the same day
* every entity reconciles: merged rows equal new rows, less duplicates collapsed, plus legacy rows kept,
  and every legacy row is matched, kept or dropped as an overlap

## Run it

Needs Python 3.10 or later. Everything runs locally on DuckDB, with no warehouse or credentials.

```bash
pip install -r requirements.txt
python scripts/generate_data.py      # writes data/raw/*.parquet
export DBT_PROFILES_DIR=.
dbt build
python scripts/export_dashboard.py   # refreshes docs/data.json for the dashboard
```

## About

Built by Tunde Rockson. I'm a data analyst/analytics engineer working in dbt, SQL and PostgreSQL.
Also see [membership-retention](https://github.com/TundeRockson/membership-retention) and
[registration-pacing](https://github.com/TundeRockson/registration-pacing).
[LinkedIn](https://www.linkedin.com/in/akintunderockson/) · [GitHub](https://github.com/TundeRockson)

© 2026 Akintunde Rockson. All rights reserved. You're welcome to read and run this code; please ask before reusing it.
