with

source as (

    select * from {{ source('new', 'memberships') }}

),

model_fields as (

    select
        -- ids
        id as new_membership_id,
        account_id as new_account_id,
        nullif(trim(legacy_id), '') as legacy_membership_id,

        -- strings
        status as membership_status,

        -- numerics
        amount::decimal(12, 2) as amount,

        -- dates
        cycle_start::date as cycle_start_date,
        cycle_end::date as cycle_end_date,

        -- timestamps
        created_at::timestamp as created_at

    from source

)

select * from model_fields
