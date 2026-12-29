with

source as (

    select * from {{ source('legacy', 'contacts') }}

),

model_fields as (

    select
        -- ids
        contactid as legacy_contact_id,
        parentcustomerid as legacy_account_id,

        -- strings
        firstname as first_name,
        lastname as last_name,
        {{ normalize_email('emailaddress1') }} as email,
        jobtitle as job_title,

        -- booleans
        statecode = 0 as is_active,

        -- timestamps
        createdon::timestamp as created_at,
        modifiedon::timestamp as modified_at

    from source

)

select * from model_fields
