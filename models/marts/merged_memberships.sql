-- Every membership cycle once: history from legacy, the migrated cycle and everything after from the new CRM.
-- A legacy cycle is dropped when it was migrated, or when the new CRM already has a cycle
-- starting the same day for the same merged account.
-- Grain: one row per merged membership cycle.

with

-- imports

legacy_memberships as (

    select * from {{ ref('stg_legacy__memberships') }}

),

new_memberships as (

    select * from {{ ref('stg_new__memberships') }}

),

account_id_map as (

    select * from {{ ref('int_account_id_map') }}

),

from_new as (

    select
        new_memberships.new_membership_id as merged_membership_id,
        new_memberships.new_membership_id,
        new_memberships.legacy_membership_id,
        account_id_map.merged_account_id,
        case when new_memberships.legacy_membership_id is null then 'new_only' else 'both' end as record_source,
        new_memberships.cycle_start_date,
        new_memberships.cycle_end_date,
        new_memberships.amount,
        new_memberships.membership_status
    from new_memberships
    inner join account_id_map
        on account_id_map.source_system = 'new'
       and account_id_map.source_account_id = new_memberships.new_account_id

),

legacy_mapped as (

    select
        legacy_memberships.*,
        account_id_map.merged_account_id
    from legacy_memberships
    inner join account_id_map
        on account_id_map.source_system = 'legacy'
       and account_id_map.source_account_id = legacy_memberships.legacy_account_id
    where legacy_memberships.legacy_membership_id not in (
        select legacy_membership_id from new_memberships where legacy_membership_id is not null
    )

),

from_legacy as (

    select
        {{ merged_id('null', 'legacy_mapped.legacy_membership_id') }} as merged_membership_id,
        null as new_membership_id,
        legacy_mapped.legacy_membership_id,
        legacy_mapped.merged_account_id,
        'legacy_only' as record_source,
        legacy_mapped.cycle_start_date,
        legacy_mapped.cycle_end_date,
        legacy_mapped.amount,
        legacy_mapped.membership_status
    from legacy_mapped
    left join from_new
        on from_new.merged_account_id = legacy_mapped.merged_account_id
       and from_new.cycle_start_date = legacy_mapped.cycle_start_date
    where from_new.merged_membership_id is null

),

final as (

    select * from from_new
    union all
    select * from from_legacy

)

select * from final
