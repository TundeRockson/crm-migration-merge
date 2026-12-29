-- Every organization once, whichever system it lives in.
-- The new CRM wins wherever a match exists; legacy fills in only what the new CRM lacks.
-- Unmigrated legacy accounts are kept with a LEG- id.
-- Grain: one row per merged account.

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

account_matches as (

    select * from {{ ref('int_account_matches') }}

),

collapsed_counts as (

    select
        surviving_new_account_id,
        count(*) - 1 as duplicates_collapsed
    from account_survivors
    group by 1

),

from_new as (

    select
        new_accounts.new_account_id as merged_account_id,
        new_accounts.new_account_id,
        account_matches.legacy_account_id,
        case when account_matches.legacy_account_id is null then 'new_only' else 'both' end as record_source,
        coalesce(account_matches.match_method, 'none') as match_method,
        new_accounts.account_name,
        coalesce(new_accounts.account_type, legacy_accounts.account_type) as account_type,
        coalesce(new_accounts.city, legacy_accounts.city) as city,
        coalesce(new_accounts.country, legacy_accounts.country) as country,
        true as is_active,
        coalesce(legacy_accounts.created_at, new_accounts.created_at) as first_created_at,
        collapsed_counts.duplicates_collapsed,
        -- someone kept editing legacy after this record had moved
        coalesce(legacy_accounts.modified_at > new_accounts.created_at, false) as legacy_edited_after_migration
    from new_accounts
    inner join account_survivors
        on account_survivors.new_account_id = new_accounts.new_account_id
       and not account_survivors.is_duplicate
    inner join collapsed_counts
        on collapsed_counts.surviving_new_account_id = new_accounts.new_account_id
    left join account_matches
        on account_matches.new_account_id = new_accounts.new_account_id
    left join legacy_accounts
        on legacy_accounts.legacy_account_id = account_matches.legacy_account_id

),

from_legacy as (

    select
        {{ merged_id('null', 'legacy_accounts.legacy_account_id') }} as merged_account_id,
        null as new_account_id,
        legacy_accounts.legacy_account_id,
        'legacy_only' as record_source,
        'none' as match_method,
        legacy_accounts.account_name,
        legacy_accounts.account_type,
        legacy_accounts.city,
        legacy_accounts.country,
        legacy_accounts.is_active,
        legacy_accounts.created_at as first_created_at,
        0 as duplicates_collapsed,
        false as legacy_edited_after_migration
    from legacy_accounts
    where legacy_accounts.legacy_account_id not in (select legacy_account_id from account_matches)

),

final as (

    select * from from_new
    union all
    select * from from_legacy

)

select * from final
