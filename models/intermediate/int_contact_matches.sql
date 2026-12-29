-- Pairs each legacy contact with the new CRM contact they became.
-- First by the legacy id stamped on the new record; then by email for people who were
-- left out of the migration and signed up again, when the email is unique on both sides
-- and both records sit on the same merged account.
-- Grain: one row per matched legacy contact.

with

-- imports

legacy_contacts as (

    select * from {{ ref('stg_legacy__contacts') }}

),

new_contacts as (

    select * from {{ ref('stg_new__contacts') }}

),

account_id_map as (

    select * from {{ ref('int_account_id_map') }}

),

by_legacy_id as (

    select
        legacy_contacts.legacy_contact_id,
        new_contacts.new_contact_id,
        'legacy_id' as match_method
    from legacy_contacts
    inner join new_contacts
        on new_contacts.legacy_contact_id = legacy_contacts.legacy_contact_id

),

unmatched_legacy as (

    select
        legacy_contacts.legacy_contact_id,
        legacy_contacts.email,
        account_id_map.merged_account_id
    from legacy_contacts
    inner join account_id_map
        on account_id_map.source_system = 'legacy'
       and account_id_map.source_account_id = legacy_contacts.legacy_account_id
    where legacy_contacts.legacy_contact_id not in (select legacy_contact_id from by_legacy_id)
      and legacy_contacts.email is not null

),

unlinked_new as (

    select
        new_contacts.new_contact_id,
        new_contacts.email,
        account_id_map.merged_account_id
    from new_contacts
    inner join account_id_map
        on account_id_map.source_system = 'new'
       and account_id_map.source_account_id = new_contacts.new_account_id
    where new_contacts.legacy_contact_id is null
      and new_contacts.email is not null

),

email_candidates as (

    select
        unmatched_legacy.legacy_contact_id,
        unlinked_new.new_contact_id,
        count(*) over (partition by unmatched_legacy.legacy_contact_id) as candidates_for_legacy,
        count(*) over (partition by unlinked_new.new_contact_id) as candidates_for_new
    from unmatched_legacy
    inner join unlinked_new
        on unlinked_new.email = unmatched_legacy.email
       and unlinked_new.merged_account_id = unmatched_legacy.merged_account_id

),

by_email as (

    select
        legacy_contact_id,
        new_contact_id,
        'email' as match_method
    from email_candidates
    where candidates_for_legacy = 1
      and candidates_for_new = 1

),

final as (

    select * from by_legacy_id
    union all
    select * from by_email

)

select * from final
