"""Generate a synthetic CRM migration for Company A, a placeholder professional association.

Company A moved from an old CRM (legacy) to a new one in two waves in 2025. Both systems'
exports are written here, with the problems real migrations leave behind:

* inactive accounts and their people were never migrated
* a few legacy accounts were migrated twice
* a few migrated records carry a mistyped legacy id
* some contacts were migrated before their account, so they sit on a holding account
* people who were never migrated signed up again in the new system with the same email
* legacy records kept being edited for a while after cutover
* old membership history stayed in legacy; only the current cycle was migrated
* the usual gaps: missing countries, emails and job titles, and placeholder names typed in

Organizations and people carry placeholder names (Organization 0001, Person 00001).

Nothing here comes from a real organization.
Run: python scripts/generate_data.py  (writes parquet files to data/raw/)
"""

import string
import uuid
from datetime import date, datetime, timedelta
from pathlib import Path

import numpy as np
import pandas as pd

SEED = 20261229
WAVES = [datetime(2025, 3, 15, 2, 0), datetime(2025, 6, 20, 2, 0)]
CUTOVER = date(2025, 7, 1)          # new CRM became the system of record
LEGACY_FROZEN = date(2025, 9, 30)   # last day anyone could edit the legacy CRM
AS_OF = date(2026, 12, 28)
HOLDING_ACCOUNT = "ACC000000000000"
OUT = Path(__file__).resolve().parents[1] / "data" / "raw"

rng = np.random.default_rng(SEED)
CITIES = [("Tampa", "United States"), ("Toronto", "Canada"), ("Leeds", "United Kingdom"),
          ("Lagos", "Nigeria"), ("Lyon", "France"), ("Pune", "India"), ("Osaka", "Japan")]

_used_new_ids = set()
_people = [0]


def new_id(prefix):
    while True:
        value = prefix + "".join(rng.choice(list(string.ascii_uppercase + string.digits), 12))
        if value not in _used_new_ids:
            _used_new_ids.add(value)
            return value


def guid():
    return str(uuid.UUID(bytes=rng.bytes(16), version=4))


def mistype(legacy_id):
    # swap one hex character, the kind of slip a hand-built load file makes
    pos = int(rng.integers(0, len(legacy_id)))
    while legacy_id[pos] == "-":
        pos = int(rng.integers(0, len(legacy_id)))
    options = [c for c in "0123456789abcdef" if c != legacy_id[pos]]
    return legacy_id[:pos] + rng.choice(options) + legacy_id[pos + 1:]


def ts(d, hour=None):
    return datetime(d.year, d.month, d.day, int(rng.integers(8, 19) if hour is None else hour),
                    int(rng.integers(0, 60)))


def rand_date(start, end):
    return start + timedelta(days=int(rng.integers(0, (end - start).days + 1)))


def person():
    _people[0] += 1
    # a few people were entered with a placeholder instead of a real name
    if rng.random() < 0.015:
        return "Unknown", "Unknown"
    return "Person", f"{_people[0]:05d}"


def org_name(number):
    return f"Organization {number:04d}"


def email_for(first, last, domain):
    if rng.random() < 0.02:
        return None
    return f"person{_people[0]:05d}.{int(rng.integers(1, 99))}@{domain}"


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    la, lc, lm = [], [], []      # legacy accounts, contacts, memberships
    na, nc, nm = [], [], []      # new accounts, contacts, memberships

    na.append(dict(id=HOLDING_ACCOUNT, name="Migration Holding Account", account_type="system",
                   billing_city=None, billing_country=None, legacy_id=None,
                   created_at=WAVES[0] - timedelta(days=1), last_modified_at=WAVES[0] - timedelta(days=1)))

    typo_accounts, inactive_accounts = [], []
    for i in range(1200):
        name = org_name(i + 1)
        city, country = CITIES[int(rng.integers(0, len(CITIES)))]
        if rng.random() < 0.03:
            city, country = None, None
        account_type = "academic" if rng.random() < 0.3 else "firm"
        domain = f"org{i + 1:04d}.example"
        joined = rand_date(date(2008, 1, 1), date(2024, 6, 30))
        active = rng.random() < 0.62
        lid = guid()
        legacy_modified = ts(rand_date(joined, date(2025, 2, 28)))
        la.append(dict(accountid=lid, name=name, accounttype=account_type, address1_city=city,
                       address1_country=country, statecode=0 if active else 1, createdon=ts(joined),
                       modifiedon=legacy_modified))

        # memberships: yearly cycles from joining until the account went inactive
        first_cycle = joined.year if joined.month >= 7 else joined.year - 1
        last_cycle = 2024 if active else int(rng.integers(first_cycle, 2024))
        legacy_cycles = []
        for year in range(first_cycle, last_cycle + 1):
            mid = guid()
            legacy_cycles.append((year, mid))
            lm.append(dict(membershipid=mid, accountid=lid, cyclestart=date(year, 7, 1),
                           cycleend=date(year + 1, 6, 30), amount=4200.0 if account_type == "firm" else 3100.0,
                           statuscode="paid", createdon=ts(date(year, 6, 1))))

        # people
        contacts = []
        for _ in range(int(rng.integers(1, 7))):
            first, last = person()
            cid = guid()
            contact_active = rng.random() < 0.85
            contacts.append((cid, first, last, email_for(first, last, domain), contact_active))
            lc.append(dict(contactid=cid, parentcustomerid=lid, firstname=first, lastname=last,
                           emailaddress1=contacts[-1][3],
                           jobtitle=None if rng.random() < 0.06 else rng.choice(["Director", "Manager", "Analyst", "Professor", "Partner"]),
                           statecode=0 if contact_active else 1, createdon=ts(rand_date(joined, date(2025, 2, 28))),
                           modifiedon=ts(rand_date(joined, date(2025, 2, 28)))))

        if not active:
            inactive_accounts.append(len(la) - 1)
            # a few people at unmigrated accounts were migrated anyway, onto the holding account
            for cid, first, last, email, contact_active in contacts:
                if rng.random() < 0.04:
                    nc.append(dict(id=new_id("CON"), account_id=HOLDING_ACCOUNT, first_name=first, last_name=last,
                                   email=email, title=None, legacy_id=cid, created_at=WAVES[1],
                                   last_modified_at=WAVES[1]))
            continue

        # migrate the account
        wave = WAVES[int(rng.integers(0, 2))]
        typo = rng.random() < 0.015
        if typo:
            typo_accounts.append(len(la) - 1)
        new_account = new_id("ACC")
        na.append(dict(id=new_account, name=name, account_type=account_type, billing_city=city,
                       billing_country=country, legacy_id=mistype(lid) if typo else lid,
                       created_at=wave, last_modified_at=wave))
        if rng.random() < 0.02:
            # migrated again in the second wave
            dupe = new_id("ACC")
            na.append(dict(id=dupe, name=name, account_type=account_type, billing_city=city,
                           billing_country=country, legacy_id=lid, created_at=WAVES[1] + timedelta(hours=1),
                           last_modified_at=WAVES[1] + timedelta(hours=1)))
            if rng.random() < 0.5:
                nc.append(dict(id=new_id("CON"), account_id=dupe, first_name=contacts[0][1],
                               last_name=contacts[0][2], email=contacts[0][3], title=None, legacy_id=None,
                               created_at=ts(rand_date(CUTOVER, AS_OF)), last_modified_at=ts(AS_OF)))

        # renamed in the new CRM, and sometimes still edited in legacy after the move
        if rng.random() < 0.08:
            na[-1]["name"] = name + " Inc."
            na[-1]["last_modified_at"] = ts(rand_date(CUTOVER, AS_OF))
        if rng.random() < 0.1:
            la[-1]["modifiedon"] = ts(rand_date(wave.date() + timedelta(days=1), LEGACY_FROZEN))
            la[-1]["name"] = name + " LLC"

        for cid, first, last, email, contact_active in contacts:
            if contact_active:
                nc.append(dict(id=new_id("CON"), account_id=new_account, first_name=first, last_name=last,
                               email=email.upper() if email and rng.random() < 0.05 else email, title=None,
                               legacy_id=cid, created_at=wave, last_modified_at=wave))
                if rng.random() < 0.012:
                    # entered again by hand under a personal email, so email matching can't catch it
                    nc.append(dict(id=new_id("CON"), account_id=new_account, first_name=first, last_name=last,
                                   email=f"{last}.{int(rng.integers(100, 999))}@personal.example", title=None,
                                   legacy_id=None, created_at=ts(rand_date(CUTOVER, AS_OF)), last_modified_at=ts(AS_OF)))
            elif email and rng.random() < 0.25:
                # left out of the migration, then came back and signed up again with the same email
                nc.append(dict(id=new_id("CON"), account_id=new_account, first_name=first, last_name=last,
                               email=" " + email + " ", title=None, legacy_id=None,
                               created_at=ts(rand_date(CUTOVER, AS_OF)), last_modified_at=ts(AS_OF)))

        # only the current cycle was migrated; later cycles exist only in the new CRM
        current_year, current_legacy = legacy_cycles[-1]
        nm.append(dict(id=new_id("MEM"), account_id=new_account, cycle_start=date(current_year, 7, 1),
                       cycle_end=date(current_year + 1, 6, 30), amount=lm[-1]["amount"], status="paid",
                       legacy_id=current_legacy, created_at=wave))
        for year in (2025, 2026):
            if date(year, 7, 1) > AS_OF or rng.random() < 0.1:
                break
            nm.append(dict(id=new_id("MEM"), account_id=new_account, cycle_start=date(year, 7, 1),
                           cycle_end=date(year + 1, 6, 30), amount=lm[-1]["amount"],
                           status="paid", legacy_id=None, created_at=ts(date(year, 6, 1))))
            if year == 2025 and rng.random() < 0.05:
                # someone also invoiced the 2025 cycle in legacy before it was frozen
                lm.append(dict(membershipid=guid(), accountid=lid, cyclestart=date(2025, 7, 1),
                               cycleend=date(2026, 6, 30), amount=lm[-1]["amount"], statuscode="paid",
                               createdon=ts(rand_date(CUTOVER, LEGACY_FROZEN))))

    # organizations that joined after cutover live only in the new CRM
    # two different legacy organizations share a name and country, so one mistyped link
    # can't be settled by name and has to go to a person
    if typo_accounts and inactive_accounts:
        twin, original = la[inactive_accounts[0]], la[typo_accounts[0]]
        twin["name"], twin["address1_city"], twin["address1_country"] = (
            original["name"], original["address1_city"], original["address1_country"])

    for k in range(140):
        name = org_name(1201 + k)
        city, country = CITIES[int(rng.integers(0, len(CITIES)))]
        created = rand_date(CUTOVER, AS_OF)
        account = new_id("ACC")
        account_type = "academic" if rng.random() < 0.3 else "firm"
        na.append(dict(id=account, name=name, account_type=account_type, billing_city=city, billing_country=country,
                       legacy_id=None, created_at=ts(created), last_modified_at=ts(created)))
        domain = f"org{1201 + k:04d}.example"
        for _ in range(int(rng.integers(1, 4))):
            first, last = person()
            nc.append(dict(id=new_id("CON"), account_id=account, first_name=first, last_name=last,
                           email=email_for(first, last, domain), title=None, legacy_id=None,
                           created_at=ts(created), last_modified_at=ts(created)))
        year = created.year if created.month >= 7 else created.year - 1
        nm.append(dict(id=new_id("MEM"), account_id=account, cycle_start=date(year, 7, 1),
                       cycle_end=date(year + 1, 6, 30), amount=4200.0 if account_type == "firm" else 3100.0,
                       status="paid", legacy_id=None, created_at=ts(created)))

    tables = {
        "legacy_accounts": pd.DataFrame(la), "legacy_contacts": pd.DataFrame(lc),
        "legacy_memberships": pd.DataFrame(lm), "new_accounts": pd.DataFrame(na),
        "new_contacts": pd.DataFrame(nc), "new_memberships": pd.DataFrame(nm),
    }
    for name, df in tables.items():
        df.to_parquet(OUT / f"{name}.parquet", index=False)
        print(f"{name:20s} {len(df):>7,} rows")


if __name__ == "__main__":
    main()
