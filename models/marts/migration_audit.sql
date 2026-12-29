-- Where every source record went, per entity, and whether the merged count adds up.
-- merged_records should equal new records, less duplicates collapsed, plus legacy records kept.
-- Grain: one row per entity.

with

-- imports

legacy_accounts as (

    select * from {{ ref('stg_legacy__accounts') }}

),

new_accounts as (

    select * from {{ ref('stg_new__accounts') }}

),

legacy_contacts as (

    select * from {{ ref('stg_legacy__contacts') }}

),

new_contacts as (

    select * from {{ ref('stg_new__contacts') }}

),

legacy_memberships as (

    select * from {{ ref('stg_legacy__memberships') }}

),

new_memberships as (

    select * from {{ ref('stg_new__memberships') }}

),

account_matches as (

    select * from {{ ref('int_account_matches') }}

),

contact_matches as (

    select * from {{ ref('int_contact_matches') }}

),

merged_accounts as (

    select * from {{ ref('merged_accounts') }}

),

merged_contacts as (

    select * from {{ ref('merged_contacts') }}

),

merged_memberships as (

    select * from {{ ref('merged_memberships') }}

),

accounts as (

    select
        'accounts' as entity,
        (select count(*) from legacy_accounts) as legacy_records,
        (select count(*) from new_accounts where not is_holding_account) as new_records,
        (select count(*) from account_matches where match_method = 'legacy_id') as matched_by_legacy_id,
        (select count(*) from account_matches where match_method != 'legacy_id') as matched_by_fallback,
        (select sum(duplicates_collapsed) from merged_accounts) as new_duplicates_collapsed,
        0 as legacy_overlaps_dropped,
        (select count(*) from merged_accounts where record_source = 'legacy_only') as legacy_records_kept,
        (select count(*) from merged_accounts where record_source = 'new_only') as new_only_records,
        (select count(*) from merged_accounts) as merged_records

),

contacts as (

    select
        'contacts' as entity,
        (select count(*) from legacy_contacts) as legacy_records,
        (select count(*) from new_contacts) as new_records,
        (select count(*) from contact_matches where match_method = 'legacy_id') as matched_by_legacy_id,
        (select count(*) from contact_matches where match_method != 'legacy_id') as matched_by_fallback,
        (select sum(duplicates_collapsed) from merged_contacts) as new_duplicates_collapsed,
        0 as legacy_overlaps_dropped,
        (select count(*) from merged_contacts where record_source = 'legacy_only') as legacy_records_kept,
        (select count(*) from merged_contacts where record_source = 'new_only') as new_only_records,
        (select count(*) from merged_contacts) as merged_records

),

memberships as (

    select
        'memberships' as entity,
        (select count(*) from legacy_memberships) as legacy_records,
        (select count(*) from new_memberships) as new_records,
        (select count(*) from new_memberships where legacy_membership_id is not null) as matched_by_legacy_id,
        0 as matched_by_fallback,
        0 as new_duplicates_collapsed,
        (select count(*) from legacy_memberships)
            - (select count(*) from new_memberships where legacy_membership_id is not null)
            - (select count(*) from merged_memberships where record_source = 'legacy_only') as legacy_overlaps_dropped,
        (select count(*) from merged_memberships where record_source = 'legacy_only') as legacy_records_kept,
        (select count(*) from merged_memberships where record_source = 'new_only') as new_only_records,
        (select count(*) from merged_memberships) as merged_records

),

unioned as (

    select * from accounts
    union all
    select * from contacts
    union all
    select * from memberships

),

final as (

    select
        *,
        new_records - new_duplicates_collapsed + legacy_records_kept as expected_merged_records,
        merged_records = new_records - new_duplicates_collapsed + legacy_records_kept as reconciles,
        -- every legacy record is matched, kept, or dropped as an overlap
        legacy_records = matched_by_legacy_id + matched_by_fallback + legacy_records_kept + legacy_overlaps_dropped
            as legacy_fully_accounted
    from unioned

)

select * from final
