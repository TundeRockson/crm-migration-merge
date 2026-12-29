-- No source record may feed two merged records, in either system.

with

merged_accounts as (

    select * from {{ ref('merged_accounts') }}

),

merged_contacts as (

    select * from {{ ref('merged_contacts') }}

),

source_ids as (

    select 'account' as entity, 'legacy' as system, legacy_account_id as source_id from merged_accounts
    union all
    select 'account', 'new', new_account_id from merged_accounts
    union all
    select 'contact', 'legacy', legacy_contact_id from merged_contacts
    union all
    select 'contact', 'new', new_contact_id from merged_contacts

)

select entity, system, source_id, count(*) as merged_rows
from source_ids
where source_id is not null
group by 1, 2, 3
having count(*) > 1
