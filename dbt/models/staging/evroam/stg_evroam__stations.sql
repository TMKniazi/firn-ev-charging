{#
  One row per EV Roam record. Extracts and types the fields we need, repairs
  swapped coordinates, and flags quality problems.

  FIELD MAP (confirmed by profiling the 31 May 2026 file): a flat JSON array of
  634 records. All values are strings; NAME/OPERATOR/OWNER/ADDRESS are upper
  case keys, the rest camelCase. Dates are d/M/yyyy or empty.
#}
with source as (

    select * from {{ source('raw', 'evroam_stations') }}

),

extracted as (

    select
        record_index,
        coalesce({{ evroam_field('OBJECTID') }}, cast(record_index as string)) as station_source_id,
        {{ evroam_field('GlobalID') }}                                 as global_id,
        {{ evroam_field('NAME') }}                                     as station_name_raw,
        {{ evroam_field('OPERATOR') }}                                 as operator_raw,
        {{ evroam_field('OWNER') }}                                    as owner_raw,
        trim({{ evroam_field('ADDRESS') }})                            as address,
        {{ evroam_field('currentType') }}                              as current_type_reported,
        -- coordinates: prefer explicit fields, fall back to GeoJSON geometry
        coalesce(try_cast({{ evroam_field('latitude') }} as double),
                 record:geometry.coordinates[1]::double)               as latitude_raw,
        coalesce(try_cast({{ evroam_field('longitude') }} as double),
                 record:geometry.coordinates[0]::double)               as longitude_raw,
        {{ evroam_field('dateFirstOperational') }}                     as date_first_operational_raw,
        try_cast({{ evroam_field('numberOfConnectors') }} as int)      as number_of_connectors_reported,
        {{ evroam_field('connectorsList') }}                           as connectors_list_raw,
        try_cast({{ evroam_field('is24Hours') }} as boolean)           as is_24_hours,
        try_cast({{ evroam_field('hasChargingCost') }} as boolean)     as has_charging_cost,
        try_cast({{ evroam_field('carParkCount') }} as int)            as car_park_count,
        _source_file,
        _loaded_at
    from source

),

standardised as (

    select
        *,
        {{ clean_text('station_name_raw') }}                           as station_name,
        {{ clean_text('operator_raw') }}                               as operator_name,
        {{ parse_flexible_timestamp('date_first_operational_raw') }}  as date_first_operational_ts,

        -- swapped lat/lon: latitude looks like a NZ longitude and vice versa
        coalesce({{ in_nz_bbox('longitude_raw', 'latitude_raw') }}
           and not {{ in_nz_bbox('latitude_raw', 'longitude_raw') }}, false) as is_latlon_swapped
    from extracted

),

repaired as (

    select
        *,
        -- an opening date after the snapshot is impossible (one record says 2030):
        -- the date is treated as unknown, the station is kept in current totals
        case when cast(date_first_operational_ts as date) <= date('{{ var("snapshot_date") }}')
             then cast(date_first_operational_ts as date) end          as date_first_operational,
        case when is_latlon_swapped then longitude_raw else latitude_raw end  as latitude,
        case when is_latlon_swapped then latitude_raw else longitude_raw end  as longitude
    from standardised

),

colocated as (

    select a.record_index, true as has_neighbour
    from repaired a
    join repaired b
      on a.record_index <> b.record_index
     and abs(a.latitude - b.latitude) < 0.0003
     and abs(a.longitude - b.longitude) < 0.0004
     and coalesce(upper(trim(a.station_name_raw)), '') <> coalesce(upper(trim(b.station_name_raw)), '')
    group by a.record_index

),

flagged as (

    select
        repaired.*,
        coalesce({{ in_nz_bbox('latitude', 'longitude') }}, false)     as is_valid_location,

        (latitude is null or longitude is null)                        as dq_is_missing_coords,
        not coalesce({{ in_nz_bbox('latitude', 'longitude') }}, false)
            and latitude is not null                                   as dq_is_outside_nz,
        is_latlon_swapped                                              as dq_is_latlon_swapped_fixed,
        (date_first_operational_ts is null)                            as dq_is_missing_operational_date,
        coalesce(cast(date_first_operational_ts as date) > date('{{ var("snapshot_date") }}'), false)
                                                                       as dq_is_future_operational_date,
        (station_name is null)                                         as dq_is_missing_name,
        (connectors_list_raw is null or trim(connectors_list_raw) = '') as dq_is_missing_connectors,
        -- same name within ~11 m (4 dp): duplicate listing, keep first
        (row_number() over (
            partition by station_name, round(latitude, 4), round(longitude, 4)
            order by repaired.record_index) > 1)                       as dq_is_duplicate,
        -- another listing under a different name within ~30 m (e.g. an old Vector
        -- record and a newer ChargeNet record for the same site): ACCEPTED, flagged
        coalesce(c.has_neighbour, false)                               as dq_is_colocated_listing
    from repaired
    left join colocated c on repaired.record_index = c.record_index

)

select
    {{ dbt_utils.generate_surrogate_key(['station_source_id', 'record_index']) }} as station_id,
    *
from flagged
