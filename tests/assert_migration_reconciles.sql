-- Fails when any entity's merged count doesn't add up or a legacy record went unaccounted for.

select *
from {{ ref('migration_audit') }}
where not reconciles
   or not legacy_fully_accounted
