-- Records a person should look at, because the merge rules declined to guess or a change may be lost.
-- Grain: one row per record and reason.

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

merged_accounts as (

    select * from {{ ref('merged_accounts') }}

),

-- the stamped legacy id points nowhere and name and country didn't settle it
unresolved_links as (

    select
        new_accounts.new_account_id as merged_account_id,
        'account' as entity,
        'legacy link points nowhere, and name and country match more than one legacy account or none' as reason,
        new_accounts.account_name,
        new_accounts.legacy_account_id as stamped_legacy_id
    from new_accounts
    inner join account_survivors
        on account_survivors.new_account_id = new_accounts.new_account_id
       and not account_survivors.is_duplicate
    left join account_matches
        on account_matches.new_account_id = new_accounts.new_account_id
    where new_accounts.legacy_account_id is not null
      and new_accounts.legacy_account_id not in (select legacy_account_id from legacy_accounts)
      and account_matches.new_account_id is null

),

late_legacy_edits as (

    select
        merged_account_id,
        'account' as entity,
        'edited in legacy after it was migrated; the new CRM value was kept' as reason,
        account_name,
        legacy_account_id as stamped_legacy_id
    from merged_accounts
    where legacy_edited_after_migration

),

final as (

    select * from unresolved_links
    union all
    select * from late_legacy_edits

)

select * from final
