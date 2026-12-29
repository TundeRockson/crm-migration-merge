-- Every person must land on a real organization, never the migration placeholder.

select *
from {{ ref('merged_contacts') }}
where merged_account_id = '{{ var("holding_account_id") }}'
   or merged_account_id is null
