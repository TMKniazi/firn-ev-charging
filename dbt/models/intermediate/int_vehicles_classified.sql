{#
  Vehicles after de-duplication, classified by powertrain and matched to a
  Territorial Authority.
  Handling decisions (see docs/data_quality_log.md):
    exact duplicates          -> EXCLUDED
    invalid / out-of-window   -> EXCLUDED from counts (is_in_scope = false)
    unmapped motive power     -> EXCLUDED, test warns so the seed gets updated
    unmatched / missing TLA   -> KEPT in national totals under ta_code 'UNK'
    content duplicates        -> EXCLUDED: identical on all 39 attributes incl.
                                 engine number and VIN11, only OBJECTID differs
    missing TLA               -> FIXED from postcode where the postcode maps to
                                 one TLA (>= 90% of other vehicles); else 'UNK'
#}
with vehicles as (

    select * from {{ ref('stg_mvr__vehicles') }}
    where not dq_is_exact_duplicate
      and not dq_is_possible_duplicate

),

-- Most common TLA per postcode, from vehicles that have one. Postcode '0' is a
-- placeholder (29k rows) and is never used.
postcode_tla as (

    select postcode, tla_normalised as tla_from_postcode
    from (
        select postcode, tla_normalised, count(*) as n,
               sum(count(*)) over (partition by postcode) as total
        from vehicles
        where tla_normalised is not null and postcode <> '0'
        group by postcode, tla_normalised
    )
    where n / total >= 0.9

),

vehicles_located as (

    select
        v.* except (tla_normalised),
        coalesce(v.tla_normalised, p.tla_from_postcode)          as tla_normalised,
        (v.tla_normalised is null and p.tla_from_postcode is not null) as dq_is_tla_filled_from_postcode
    from vehicles v
    left join postcode_tla p
        on v.tla_normalised is null and v.postcode = p.postcode

),

motive_power as (

    select * from {{ ref('motive_power_mapping') }}

),

overrides as (

    select * from {{ ref('tla_name_overrides') }}

),

regions as (

    select ta_code, ta_name, ta_name_normalised from {{ ref('int_regions') }}

),

joined as (

    select
        v.*,
        coalesce(mp.powertrain, 'UNMAPPED')                    as powertrain,
        coalesce(mp.plugs_in, false)                           as plugs_in,
        v.vehicle_type in (
            {%- for t in var('light_vehicle_types') %}'{{ t }}'{{ "," if not loop.last }}{% endfor -%}
        )                                                      as is_light_vehicle,
        coalesce(r.ta_code, 'UNK')                             as ta_code,
        (mp.powertrain is null)                                as dq_is_unmapped_motive_power,
        (r.ta_code is null and v.tla_normalised is not null)   as dq_is_unmatched_tla
    from vehicles_located v
    left join motive_power mp
        on v.motive_power_clean = mp.motive_power_clean
    left join overrides o
        on v.tla_normalised = o.source_name_normalised
    left join regions r
        on coalesce(o.ta_name_normalised, v.tla_normalised) = r.ta_name_normalised

)

select
    *,
    (
        not dq_is_missing_id
        and not dq_is_invalid_reg_date
        and not dq_is_before_window
        and not dq_is_after_snapshot
        and not dq_is_unmapped_motive_power
    ) as is_in_scope
from joined
