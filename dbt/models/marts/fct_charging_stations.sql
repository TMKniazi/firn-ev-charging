{#
  Grain: one public charging station (site), valid NZ location, de-duplicated.
  Capacity columns count OPERATIVE connectors only.
#}
select
    station_id,
    station_name,
    operator_name,
    address,
    latitude,
    longitude,
    ta_code,
    date_first_operational,
    operational_year,
    -- stations opened before the analysis window count in the 2015 base
    -- (greatest() ignores NULLs, so guard it: undated stations must stay NULL)
    case when operational_year is not null
         then greatest(operational_year, {{ var('analysis_start_year') }}) end as trend_year,
    connectors_operative,
    fast_connectors_operative,
    total_kw_operative,
    max_kw,
    is_fast_station,
    case when is_fast_station then 'Fast (DC >= {{ var("fast_charger_min_kw") }} kW)'
         else 'Standard' end                                    as charger_class,
    is_24_hours,
    has_charging_cost,
    ta_assignment_method,
    dq_is_missing_operational_date,
    dq_is_latlon_swapped_fixed,
    dq_is_connectors_unparsed,
    dq_is_colocated_listing
from {{ ref('int_stations_located') }}
