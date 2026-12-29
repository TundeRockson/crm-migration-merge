with

source as (

    select * from {{ source('new', 'contacts') }}

),

model_fields as (

    select
        -- ids
        id as new_contact_id,
        account_id as new_account_id,
        nullif(trim(legacy_id), '') as legacy_contact_id,

        -- strings
        first_name,
        last_name,
        {{ normalize_email('email') }} as email,
        title as job_title,

        -- timestamps
        created_at::timestamp as created_at,
        last_modified_at::timestamp as modified_at

    from source

)

select * from model_fields
