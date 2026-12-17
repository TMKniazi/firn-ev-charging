{# One row per Territorial Authority, plus 'UNK' for vehicles with no usable TLA. #}
select
    ta_code,
    ta_name,
    land_area_km2,
    population_latest,
    population_year_latest,
    st_astext(st_centroid(geom))   as centroid_wkt,
    st_y(st_centroid(geom))        as centroid_latitude,
    st_x(st_centroid(geom))        as centroid_longitude,
    false                          as is_unknown
from {{ ref('int_regions') }}

union all

select 'UNK', 'Unknown / unmatched location', null, null, null, null, null, null, true
