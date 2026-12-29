-- Pairs each legacy account with the new CRM account it became.
-- First by the legacy id stamped on the new record; then, for new records whose
-- legacy id points nowhere (mistyped), by name and country when exactly one candidate fits each way.
-- Grain: one row per matched legacy account.

with

-- imports

legacy_accounts as (

    select * from {{ ref('stg_legacy__accounts') }}

),

new_accounts as (

    select * from {{ ref('stg_new__accounts') }}

),

account_survivors as (

    select * from {{ ref('int_account_survivors') }}

),

by_legacy_id as (

    select distinct
        legacy_accounts.legacy_account_id,
        account_survivors.surviving_new_account_id as new_account_id,
        'legacy_id' as match_method
    from legacy_accounts
    inner join account_survivors
        on account_survivors.legacy_account_id = legacy_accounts.legacy_account_id

),

-- survivors whose stamped legacy id matches no legacy account
orphaned_links as (

    select new_accounts.*
    from new_accounts
    inner join account_survivors
        on account_survivors.new_account_id = new_accounts.new_account_id
       and not account_survivors.is_duplicate
    where new_accounts.legacy_account_id is not null
      and new_accounts.legacy_account_id not in (select legacy_account_id from legacy_accounts)

),

unmatched_legacy as (

    select *
    from legacy_accounts
    where legacy_account_id not in (select legacy_account_id from by_legacy_id)

),

name_candidates as (

    select
        unmatched_legacy.legacy_account_id,
        orphaned_links.new_account_id,
        count(*) over (partition by unmatched_legacy.legacy_account_id) as candidates_for_legacy,
        count(*) over (partition by orphaned_links.new_account_id) as candidates_for_new
    from unmatched_legacy
    inner join orphaned_links
        on {{ normalize_name('orphaned_links.account_name') }} = {{ normalize_name('unmatched_legacy.account_name') }}
       and orphaned_links.country = unmatched_legacy.country

),

by_name as (

    select
        legacy_account_id,
        new_account_id,
        'name_and_country' as match_method
    from name_candidates
    where candidates_for_legacy = 1
      and candidates_for_new = 1

),

final as (

    select * from by_legacy_id
    union all
    select * from by_name

)

select * from final
