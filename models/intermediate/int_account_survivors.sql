-- Accounts migrated in both waves collapse onto the earliest record.
-- Grain: one row per new CRM account, holding account excluded.

with

-- imports

new_accounts as (

    select * from {{ ref('stg_new__accounts') }}

),

ranked as (

    select
        new_account_id,
        legacy_account_id,
        created_at,
        first_value(new_account_id) over (
            partition by coalesce(legacy_account_id, new_account_id)
            order by created_at, new_account_id
        ) as surviving_new_account_id
    from new_accounts
    where not is_holding_account

),

final as (

    select
        new_account_id,
        surviving_new_account_id,
        legacy_account_id,
        new_account_id != surviving_new_account_id as is_duplicate
    from ranked

)

select * from final
