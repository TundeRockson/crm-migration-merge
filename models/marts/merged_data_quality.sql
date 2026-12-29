-- Gaps and likely duplicates left in the merged records, for the clean-up after the merge.
-- Possible duplicates are flagged, never collapsed: a person decides.
-- Grain: one row per merged record per issue.

with

-- imports

merged_accounts as (

    select * from {{ ref('merged_accounts') }}

),

merged_contacts as (

    select * from {{ ref('merged_contacts') }}

),

merged_memberships as (

    select * from {{ ref('merged_memberships') }}

),

contact_counts as (

    select merged_account_id, count(*) as contacts
    from merged_contacts
    group by 1

),

membership_counts as (

    select merged_account_id, count(*) as memberships
    from merged_memberships
    group by 1

),

-- how many merged accounts share each name and country
accounts_counted as (

    select
        *,
        count(*) over (partition by {{ normalize_name('account_name') }}, country) as same_name_and_country
    from merged_accounts

),

contacts_counted as (

    select
        *,
        lower(first_name) in ('unknown', 'test', 'tbd', 'n/a')
            or lower(last_name) in ('unknown', 'test', 'tbd', 'n/a') as has_placeholder_name,
        count(*) over (partition by merged_account_id, lower(first_name), lower(last_name)) as same_name_on_account
    from merged_contacts

),

account_issues as (

    select
        accounts_counted.merged_account_id as merged_record_id,
        accounts_counted.merged_account_id,
        'account' as entity,
        issue,
        accounts_counted.account_name as record_name,
        accounts_counted.record_source,
        accounts_counted.is_active
    from accounts_counted
    left join contact_counts
        on contact_counts.merged_account_id = accounts_counted.merged_account_id
    left join membership_counts
        on membership_counts.merged_account_id = accounts_counted.merged_account_id
    cross join unnest([
        case when accounts_counted.country is null then 'No country' end,
        case when contact_counts.contacts is null then 'No contacts' end,
        case when membership_counts.memberships is null then 'No membership history' end,
        case when accounts_counted.same_name_and_country > 1 then 'Possible duplicate (same name and country)' end
    ]) as issues (issue)
    where issue is not null

),

contact_issues as (

    select
        contacts_counted.merged_contact_id as merged_record_id,
        contacts_counted.merged_account_id,
        'contact' as entity,
        issue,
        concat_ws(' ', contacts_counted.first_name, contacts_counted.last_name) as record_name,
        contacts_counted.record_source,
        contacts_counted.is_active
    from contacts_counted
    cross join unnest([
        case when contacts_counted.email is null then 'No email' end,
        case when contacts_counted.job_title is null then 'No job title' end,
        case when contacts_counted.has_placeholder_name then 'Placeholder name' end,
        case when not contacts_counted.has_placeholder_name and contacts_counted.same_name_on_account > 1
             then 'Possible duplicate (same name on the account)' end
    ]) as issues (issue)
    where issue is not null

),

final as (

    select * from account_issues
    union all
    select * from contact_issues

)

select * from final
