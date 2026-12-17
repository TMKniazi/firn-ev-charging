{#
  One row per connector GROUP per station.
  EV Roam publishes connectors grouped as text, e.g.
    {AC, 22 kW, Type 2 Socketed, Status: Operative, Count:2}, {DC, 50 kW, CHAdeMO, Status: Operative, Count:1}
  This model splits the groups and parses each part with regex.
  Confirmed by profiling: every station has a list, 1,251 groups in total,
  statuses Operative / Inoperative / Unknown.
#}
with stations as (

    select station_id, connectors_list_raw
    from {{ ref('stg_evroam__stations') }}
    where connectors_list_raw is not null

),

groups as (

    select
        s.station_id,
        pos                                     as connector_group_index,
        trim(col)                               as group_text
    from stations s
    lateral view posexplode(
        split(
            regexp_replace(trim(s.connectors_list_raw), '^\\s*\\[?\\s*\\{|\\}\\s*\\]?\\s*$', ''),
            '\\}\\s*,?\\s*\\{'
        )
    ) g as pos, col

),

parsed as (

    select
        station_id,
        connector_group_index,
        group_text,
        nullif(upper(regexp_extract(group_text, '\\b(AC|DC)\\b', 1)), '')          as current_type_reported,
        try_cast(regexp_extract(group_text, '([0-9]+(\\.[0-9]+)?)\\s*kW', 1) as double) as power_kw_reported,
        nullif(trim(element_at(split(group_text, ','), 3)), '')                     as connector_type,
        nullif(upper(trim(regexp_extract(group_text, 'Status:\\s*([^,}]+)', 1))), '') as connector_status,
        try_cast(regexp_extract(group_text, 'Count:\\s*([0-9]+)', 1) as int)        as connector_count_raw
    from groups

),

corrected as (

    select
        *,
        -- The plug type decides AC vs DC: Type 1/Type 2 socketed or tethered plugs
        -- are AC; CCS and CHAdeMO are DC. Profiling found legacy records labelled
        -- "DC, 3 kW, Type 2 Tethered" - physically AC. FIXED from the plug type.
        case
            when connector_type rlike '(?i)CCS|CHADEMO'               then 'DC'
            when connector_type rlike '(?i)TYPE [12] (SOCKETED|TETHERED)' then 'AC'
            else current_type_reported
        end                                                        as current_type,
        -- A Type 1 plug cannot exceed 7.4 kW (single phase). Values above that
        -- (e.g. "AC, 32 kW, Type 1 Tethered") are almost certainly amps: CAPPED.
        case
            when connector_type rlike '(?i)TYPE 1 (SOCKETED|TETHERED)' and power_kw_reported > 7.4
                then 7.4
            else power_kw_reported
        end                                                        as power_kw
    from parsed

)

select
    {{ dbt_utils.generate_surrogate_key(['station_id', 'connector_group_index']) }} as connector_group_id,
    *,
    coalesce(connector_count_raw, 1)                         as connector_count,

    (current_type <> coalesce(current_type_reported, ''))    as dq_is_current_type_corrected,
    (power_kw <> power_kw_reported)                          as dq_is_kw_capped,
    (power_kw is null or power_kw <= 0)                      as dq_is_invalid_kw,
    (power_kw > 400)                                          as dq_is_implausible_high_kw,
    (current_type = 'AC' and power_kw > 43)                   as dq_is_ac_kw_too_high,
    (current_type = 'DC' and power_kw < 20)                   as dq_is_dc_kw_low,
    (current_type is null)                                    as dq_is_missing_current_type,
    (connector_count_raw is null)                             as dq_is_count_defaulted,
    -- Inoperative AND Unknown status are both excluded from supply: a driver
    -- cannot rely on them. (Unknown = mostly stale 2016 Vector records.)
    (coalesce(connector_status, 'UNKNOWN') <> 'OPERATIVE')   as is_not_operative,
    (connector_status = 'UNKNOWN')                            as dq_is_status_unknown
from corrected
