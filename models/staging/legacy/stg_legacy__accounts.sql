with

source as (

    select * from {{ source('legacy', 'accounts') }}

),

model_fields as (

    select
        -- ids
        accountid as legacy_account_id,

        -- strings
        name as account_name,
        accounttype as account_type,
        address1_city as city,
        address1_country as country,

        -- booleans
        statecode = 0 as is_active,

        -- timestamps
        createdon::timestamp as created_at,
        modifiedon::timestamp as modified_at

    from source

)

select * from model_fields
