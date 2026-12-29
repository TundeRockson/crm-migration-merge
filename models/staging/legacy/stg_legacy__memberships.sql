with

source as (

    select * from {{ source('legacy', 'memberships') }}

),

model_fields as (

    select
        -- ids
        membershipid as legacy_membership_id,
        accountid as legacy_account_id,

        -- strings
        statuscode as membership_status,

        -- numerics
        amount::decimal(12, 2) as amount,

        -- dates
        cyclestart::date as cycle_start_date,
        cycleend::date as cycle_end_date,

        -- timestamps
        createdon::timestamp as created_at

    from source

)

select * from model_fields
