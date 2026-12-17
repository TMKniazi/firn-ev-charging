{#
  One row per raw register row (no rows dropped here).
  Renames, casts and standardises the columns we need, and adds data-quality
  flags so every exclusion downstream is explicit and countable.
  Only the columns relevant to the question are kept (the register has ~40).
#}
with source as (

    select * from {{ source('raw', 'mvr_vehicles') }}

),

typed as (

    select
        try_cast(OBJECTID as bigint)                          as vehicle_id,
        OBJECTID                                              as vehicle_id_raw,

        -- what kind of vehicle
        {{ clean_text('MOTIVE_POWER') }}                      as motive_power_clean,
        MOTIVE_POWER                                          as motive_power_raw,
        {{ clean_text('VEHICLE_TYPE') }}                      as vehicle_type,
        {{ clean_text('VEHICLE_USAGE') }}                     as vehicle_usage,
        {{ clean_text('INDUSTRY_CLASS') }}                    as industry_class,
        {{ clean_text('MAKE') }}                              as make,
        {{ clean_text('MODEL') }}                             as model,
        try_cast(VEHICLE_YEAR as int)                         as vehicle_year,
        {{ clean_text('IMPORT_STATUS') }}                     as import_status,

        -- when
        try_cast(FIRST_NZ_REGISTRATION_YEAR as int)           as first_reg_year,
        try_cast(FIRST_NZ_REGISTRATION_MONTH as int)          as first_reg_month,

        -- where
        TLA                                                   as tla_raw,
        {{ normalise_place_name('TLA') }}                     as tla_normalised,
        nullif(trim(POSTCODE), '')                            as postcode,

        -- identifiers used only for duplicate detection
        {{ clean_text('VIN11') }}                             as vin11,
        {{ clean_text('CHASSIS7') }}                          as chassis7,

        _rescued_data,
        _source_file,
        _loaded_at,

        -- hash of the full original row except OBJECTID / load metadata
        xxhash64(to_json(struct(* except (OBJECTID, _rescued_data, _source_file, _loaded_at))))
                                                              as content_hash,
        xxhash64(to_json(struct(* except (_rescued_data, _source_file, _loaded_at))))
                                                              as full_row_hash
    from source

),

flagged as (

    select
        *,
        case when first_reg_year between 1900 and 2100
                  and first_reg_month between 1 and 12
             then make_date(first_reg_year, first_reg_month, 1)
        end                                                   as first_reg_month_start,

        -- ---------- data-quality flags ----------
        (_rescued_data is not null)                           as dq_is_malformed_row,
        (vehicle_id is null)                                  as dq_is_missing_id,
        (first_reg_year is null
           or first_reg_month is null
           or first_reg_month not between 1 and 12)           as dq_is_invalid_reg_date,
        coalesce(first_reg_year < {{ var('analysis_start_year') }}, false)
                                                              as dq_is_before_window,
        {%- set snap = var('snapshot_date') %}
        coalesce(first_reg_year * 100 + coalesce(first_reg_month, 1)
            > {{ snap[0:4] }}{{ snap[5:7] }}, false)          as dq_is_after_snapshot,
        (tla_normalised is null)                              as dq_is_missing_tla,
        (motive_power_clean is null)                          as dq_is_missing_motive_power,
        -- exact copy of another row (including OBJECTID): certain duplicate
        (row_number() over (partition by full_row_hash order by vehicle_id) > 1)
                                                              as dq_is_exact_duplicate,
        -- same OBJECTID but different content: conflicting records
        (size(collect_set(full_row_hash) over (partition by vehicle_id)) > 1)
                                                              as dq_is_conflicting_id,
        -- identical content under a different OBJECTID: *possible* duplicate.
        -- VIN11 is not unique per vehicle, so this cannot be proven; accepted & reported.
        (row_number() over (partition by content_hash order by vehicle_id) > 1)
                                                              as dq_is_possible_duplicate
    from typed

)

select * from flagged
