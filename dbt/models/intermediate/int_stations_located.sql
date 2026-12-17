{#
  Public charging stations assigned to a Territorial Authority by point-in-
  polygon (Databricks spatial SQL), with connector capacity aggregated.

  Why spatial rather than the address text: addresses are free text and
  inconsistent; coordinates are the reliable field.
  Generalised boundaries cut the coastline, so wharf/beachfront chargers can
  fall just outside every polygon. Those get the NEAREST TA (flagged).
#}
with stations as (

    select *, st_point(longitude, latitude, 4326) as pt
    from {{ ref('stg_evroam__stations') }}
    where not dq_is_duplicate          -- duplicates: EXCLUDED
      and is_valid_location            -- outside NZ / no coords: EXCLUDED

),

regions as (

    select ta_code, geom from {{ ref('int_regions') }}

),

contained as (

    select s.station_id, r.ta_code, 'contained' as ta_assignment_method, 0.0 as distance_deg
    from stations s
    join regions r on st_contains(r.geom, s.pt)

),

nearest as (

    select s.station_id, r.ta_code, 'nearest' as ta_assignment_method,
           st_distance(r.geom, s.pt) as distance_deg
    from stations s
    left anti join contained c on s.station_id = c.station_id
    cross join regions r
    qualify row_number() over (partition by s.station_id order by st_distance(r.geom, s.pt)) = 1

),

assigned as (

    select * from (
        select * from contained
        union all
        select * from nearest
    )
    -- a point exactly on a shared border can match two TAs: keep one
    qualify row_number() over (partition by station_id order by ta_assignment_method, ta_code) = 1

),

connectors as (

    select
        station_id,
        sum(connector_count)                                                    as connectors_listed,
        sum(case when not is_not_operative then connector_count else 0 end)    as connectors_operative,
        sum(case when not is_not_operative and current_type = 'DC'
                      and power_kw >= {{ var('fast_charger_min_kw') }}
                      and not dq_is_implausible_high_kw
                 then connector_count else 0 end)                               as fast_connectors_operative,
        -- kW only from valid ratings; invalid/implausible kW EXCLUDED from capacity
        sum(case when not is_not_operative and not dq_is_invalid_kw
                      and not dq_is_implausible_high_kw
                 then connector_count * power_kw else 0 end)                    as total_kw_operative,
        max(case when not dq_is_invalid_kw and not dq_is_implausible_high_kw
                 then power_kw end)                                             as max_kw,
        count_if(dq_is_invalid_kw or dq_is_implausible_high_kw)                 as connector_groups_bad_kw
    from {{ ref('stg_evroam__connectors') }}
    group by station_id

)

select
    s.station_id,
    s.station_source_id,
    s.station_name,
    s.operator_name,
    s.address,
    s.latitude,
    s.longitude,
    s.date_first_operational,
    year(s.date_first_operational)                    as operational_year,
    s.is_24_hours,
    s.has_charging_cost,
    a.ta_code,
    a.ta_assignment_method,
    a.distance_deg * 111.0                            as distance_to_ta_km_approx,
    -- no parsable connectors: fall back to the reported connector count, kW unknown
    coalesce(c.connectors_operative, s.number_of_connectors_reported, 0) as connectors_operative,
    coalesce(c.fast_connectors_operative, 0)          as fast_connectors_operative,
    coalesce(c.total_kw_operative, 0)                 as total_kw_operative,
    c.max_kw,
    (coalesce(c.fast_connectors_operative, 0) > 0)    as is_fast_station,
    (c.station_id is null)                            as dq_is_connectors_unparsed,
    coalesce(c.connector_groups_bad_kw, 0)            as connector_groups_bad_kw,
    s.dq_is_latlon_swapped_fixed,
    s.dq_is_missing_operational_date,
    s.dq_is_future_operational_date,
    s.dq_is_colocated_listing,
    -- numberOfConnectors disagrees with the parsed list (one says 40 for 4 plugs):
    -- the itemised list is used. FIXED.
    coalesce(c.connectors_listed <> s.number_of_connectors_reported, false) as dq_is_connector_count_mismatch,
    (a.ta_assignment_method = 'nearest' and a.distance_deg * 111.0 > 5) as dq_is_far_from_any_ta
from stations s
left join assigned a on s.station_id = a.station_id
left join connectors c on s.station_id = c.station_id
