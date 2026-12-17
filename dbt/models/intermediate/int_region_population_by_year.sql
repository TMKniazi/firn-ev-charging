{#
  Population per TA per analysis year. Years after the latest estimate carry
  the latest value forward (flagged), so per-capita ratios exist for 2026.
#}
with years as (

    select explode(sequence({{ var('analysis_start_year') }}, {{ var('snapshot_date')[0:4] }})) as year

),

regions as (

    select ta_code from {{ ref('int_regions') }}

),

pop as (

    select ta_code, population_year, population
    from {{ ref('stg_statsnz__ta_population') }}

),

spine as (

    select r.ta_code, y.year
    from regions r cross join years y

)

select
    s.ta_code,
    s.year,
    p.population,
    p.population_year                       as population_source_year,
    (p.population_year < s.year)            as is_carried_forward
from spine s
left join pop p
    on s.ta_code = p.ta_code
   and p.population_year <= s.year
qualify row_number() over (partition by s.ta_code, s.year order by p.population_year desc) = 1
