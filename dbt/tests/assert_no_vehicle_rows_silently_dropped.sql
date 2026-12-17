-- Every raw register row must be accounted for: either in the fact table, or
-- excluded by a named data-quality rule. Returns a row (= fails) if not.
with raw_rows as (
    select count(*) as n from {{ source('raw', 'mvr_vehicles') }}
),
staged as (
    select
        count(*)                                        as n_staged,
        count_if(dq_is_exact_duplicate or dq_is_possible_duplicate) as n_dupes
    from {{ ref('stg_mvr__vehicles') }}
),
classified as (
    select count_if(not is_in_scope) as n_out_of_scope from {{ ref('int_vehicles_classified') }}
),
fact as (
    select count(*) as n_fact from {{ ref('fct_vehicle_registrations') }}
)
select *
from raw_rows, staged, classified, fact
where raw_rows.n <> staged.n_staged
   or staged.n_staged <> fact.n_fact + staged.n_dupes + classified.n_out_of_scope
