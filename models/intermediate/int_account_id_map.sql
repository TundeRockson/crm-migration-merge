-- Any account id from either system -> merged account id. All foreign keys go through this.
-- Grain: one row per source system and account id.

with

-- imports

legacy_accounts as (

    select * from {{ ref('stg_legacy__accounts') }}

),

account_survivors as (

    select * from {{ ref('int_account_survivors') }}

),

account_matches as (

    select * from {{ ref('int_account_matches') }}

),

new_ids as (

    select
        'new' as source_system,
        new_account_id as source_account_id,
        surviving_new_account_id as merged_account_id
    from account_survivors

),

legacy_ids as (

    select
        'legacy' as source_system,
        legacy_accounts.legacy_account_id as source_account_id,
        {{ merged_id('account_matches.new_account_id', 'legacy_accounts.legacy_account_id') }} as merged_account_id
    from legacy_accounts
    left join account_matches
        on account_matches.legacy_account_id = legacy_accounts.legacy_account_id

),

final as (

    select * from new_ids
    union all
    select * from legacy_ids

)

select * from final
