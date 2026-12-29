-- Every person once, on the right merged account.
-- People the new CRM parked on its holding account go back to their organization through legacy.
-- People entered twice in the new CRM on the same account collapse by email, keeping the
-- record linked to legacy, else the oldest.
-- Grain: one row per merged contact.

with

-- imports

legacy_contacts as (

    select * from {{ ref('stg_legacy__contacts') }}

),

new_contacts as (

    select * from {{ ref('stg_new__contacts') }}

),

new_accounts as (

    select * from {{ ref('stg_new__accounts') }}

),

contact_matches as (

    select * from {{ ref('int_contact_matches') }}

),

account_id_map as (

    select * from {{ ref('int_account_id_map') }}

),

new_with_accounts as (

    select
        new_contacts.*,
        contact_matches.legacy_contact_id as matched_legacy_contact_id,
        contact_matches.match_method,
        legacy_contacts.job_title as legacy_job_title,
        legacy_contacts.is_active as legacy_is_active,
        -- holding account: use the organization the person had in legacy
        case
            when new_accounts.is_holding_account then legacy_map.merged_account_id
            else new_map.merged_account_id
        end as merged_account_id
    from new_contacts
    inner join new_accounts
        on new_accounts.new_account_id = new_contacts.new_account_id
    left join contact_matches
        on contact_matches.new_contact_id = new_contacts.new_contact_id
    left join legacy_contacts
        on legacy_contacts.legacy_contact_id = contact_matches.legacy_contact_id
    left join account_id_map as new_map
        on new_map.source_system = 'new'
       and new_map.source_account_id = new_contacts.new_account_id
    left join account_id_map as legacy_map
        on legacy_map.source_system = 'legacy'
       and legacy_map.source_account_id = legacy_contacts.legacy_account_id

),

new_ranked as (

    select
        *,
        row_number() over (
            partition by merged_account_id, coalesce(email, new_contact_id)
            order by matched_legacy_contact_id is null, created_at, new_contact_id
        ) as copy_number,
        count(*) over (partition by merged_account_id, coalesce(email, new_contact_id)) - 1 as duplicates_collapsed
    from new_with_accounts

),

from_new as (

    select
        new_contact_id as merged_contact_id,
        new_contact_id,
        matched_legacy_contact_id as legacy_contact_id,
        merged_account_id,
        case when matched_legacy_contact_id is null then 'new_only' else 'both' end as record_source,
        coalesce(match_method, 'none') as match_method,
        first_name,
        last_name,
        email,
        coalesce(job_title, legacy_job_title) as job_title,
        true as is_active,
        duplicates_collapsed
    from new_ranked
    where copy_number = 1

),

from_legacy as (

    select
        {{ merged_id('null', 'legacy_contacts.legacy_contact_id') }} as merged_contact_id,
        null as new_contact_id,
        legacy_contacts.legacy_contact_id,
        account_id_map.merged_account_id,
        'legacy_only' as record_source,
        'none' as match_method,
        legacy_contacts.first_name,
        legacy_contacts.last_name,
        legacy_contacts.email,
        legacy_contacts.job_title,
        legacy_contacts.is_active,
        0 as duplicates_collapsed
    from legacy_contacts
    inner join account_id_map
        on account_id_map.source_system = 'legacy'
       and account_id_map.source_account_id = legacy_contacts.legacy_account_id
    where legacy_contacts.legacy_contact_id not in (select legacy_contact_id from contact_matches)

),

final as (

    select * from from_new
    union all
    select * from from_legacy

)

select * from final
