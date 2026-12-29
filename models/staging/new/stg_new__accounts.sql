with

source as (

    select * from {{ source('new', 'accounts') }}

),

model_fields as (

    select
        -- ids
        id as new_account_id,
        nullif(trim(legacy_id), '') as legacy_account_id,

        -- strings
        name as account_name,
        account_type,
        billing_city as city,
        billing_country as country,

        -- booleans
        id = '{{ var("holding_account_id") }}' as is_holding_account,

        -- timestamps
        created_at::timestamp as created_at,
        last_modified_at::timestamp as modified_at

    from source

)

select * from model_fields
