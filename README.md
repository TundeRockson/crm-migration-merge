# CRM migration merge in dbt

A dbt project that merges two CRMs during a migration into one clean set of tables: every
organization, person and membership cycle exactly once, with one id convention and every
foreign key pointing at the right merged record.

The new CRM wins wherever a match exists. Legacy records that were never migrated are kept.
Nothing is silently dropped: an audit model accounts for every source row, and a test fails the
build if the counts don't reconcile.

**[Open the dashboard](https://tunderockson.github.io/crm-migration-merge-dbt/)**: where every record went,
what's left to clean up, and what a person needs to settle.

[![Migration audit dashboard](docs/dashboard.png)](https://tunderockson.github.io/crm-migration-merge-dbt/)

The data is synthetic. It describes Company A, a placeholder professional association that moved to a
new CRM in two waves in 2025. Organizations and people carry placeholder names. A seeded script creates both systems' exports, so
anyone can rebuild every number here.

This project is based on work I've done on the job, anonymized and rebuilt from scratch for this repo.
No employer code, data or names are included.

## At a glance

| | |
|---|---|
| **Question** | How do you merge two CRMs mid-migration without losing or double counting anyone? |
| **Output** | Merged accounts, contacts and memberships with one id convention, an audit of every source row, a clean-up list, a review queue and a dashboard |
| **Method** | Ordered matching rules (stamped id, then name and country, then email), each applied only when exactly one candidate fits |
| **Scale** | 1,200 legacy and 889 new organizations, 7,000 contact records and 11,700 membership records across both systems |
| **Checks** | 46 dbt tests on keys, foreign keys and one-to-one matching, plus a reconciliation test that fails the build if any row goes missing |

**Tools used**

| Area | Tools |
|---|---|
| Transformation | dbt Core with the dbt-duckdb adapter, DuckDB |
| SQL | window functions for survivorship, anti-joins, deterministic matching with uniqueness checks, id mapping |
| dbt features | staging, intermediate and mart layers, a custom generic test, singular reconciliation tests |
| Python | numpy, pandas and pyarrow for the synthetic exports of both systems; DuckDB for the dashboard export |
| Dashboard | HTML, CSS and JavaScript with Vega-Lite charts, light and dark themes, served by GitHub Pages |
| Engineering | Git, GitHub Actions CI, Mermaid diagrams |

**Where to look first:** `models/intermediate/int_account_matches.sql` for the matching rules,
`models/intermediate/int_account_id_map.sql` for the id translation, and `models/marts/migration_audit.sql`
for the reconciliation, and `docs/index.html` for the dashboard.

## The problems it solves

Migrations rarely go cleanly. The generator plants each of these, and the project handles each one:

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

When a rule can't decide safely, it doesn't guess. In this dataset two different legacy
organizations share a name and country, so one mistyped link stays unmatched and lands in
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

Built by Tunde Rockson. I'm an analytics engineer working in dbt, SQL and PostgreSQL.
Also see [membership-retention-dbt](https://github.com/TundeRockson/membership-retention-dbt) and
[registration-pacing-dbt](https://github.com/TundeRockson/registration-pacing-dbt).
[LinkedIn](https://www.linkedin.com/in/akintunderockson/) · [GitHub](https://github.com/TundeRockson)

© 2026 Akintunde Rockson. All rights reserved. You're welcome to read and run this code; please ask before reusing it.
