{#
  Stats NZ Territorial Authority 2025 boundaries.
  Column names follow the Datafinder export (TA2025_V1_00 ...). If your export
  uses a different year (e.g. TA2023), change the column names in this model only.
#}
with source as (

    select * from {{ source('raw', 'statsnz_ta_boundaries') }}

)

select
    TA2025_V1_00                                     as ta_code,
    TA2025_V1_00_NAME                                as ta_name,
    {{ normalise_place_name('TA2025_V1_00_NAME_ASCII') }} as ta_name_normalised,
    try_cast(LAND_AREA_SQ_KM as double)              as land_area_km2,
    st_geomfromwkt(WKT, 4326)                        as geom,
    (TA2025_V1_00 = '999')                           as is_area_outside_ta
from source
where WKT is not null
