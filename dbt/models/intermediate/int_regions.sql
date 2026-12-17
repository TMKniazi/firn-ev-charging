{#
  Territorial authorities with their latest population.
  'Area Outside Territorial Authority' (code 999, mostly water) is excluded.
#}
with boundaries as (

    select * from {{ ref('stg_statsnz__ta_boundaries') }}
    where not is_area_outside_ta

),

population_latest as (

    select ta_code, population, population_year
    from {{ ref('stg_statsnz__ta_population') }}
    where population_year <= {{ var('snapshot_date')[0:4] }}
    qualify row_number() over (partition by ta_code order by population_year desc) = 1

)

select
    b.ta_code,
    b.ta_name,
    b.ta_name_normalised,
    b.land_area_km2,
    b.geom,
    p.population           as population_latest,
    p.population_year      as population_year_latest,
    (p.population is null) as dq_is_missing_population
from boundaries b
left join population_latest p
    on b.ta_code = p.ta_code
