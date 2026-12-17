{#
  Stats NZ subnational population estimates by TA, one row per TA per year.
  Source: Aotearoa Data Explorer, "Subnational population estimates (TALB) ...
  1996-2026 (2026 boundaries)", filtered to total age, total sex, 2015-2026.
  89 areas: 67 TAs (3-digit codes = Stats NZ TA codes), Auckland local boards
  (5-digit codes) and the NZ total. Only TA rows are kept. Joined on CODE, not name.

  OPTIONAL SOURCE: if raw.statsnz_ta_population has not been loaded, this
  model returns zero rows and per-capita measures are simply blank.
#}
{%- set src = source('raw', 'statsnz_ta_population') -%}
{%- set rel = adapter.get_relation(database=src.database, schema=src.schema,
                                   identifier=src.identifier) if execute else src -%}
{%- if rel is none %}
select
    cast(null as string) as ta_code,
    cast(null as string) as ta_name_raw,
    cast(null as string) as ta_name_normalised,
    cast(null as int)    as population_year,
    cast(null as double) as population
where false
{%- else %}

{% set col_area_name  = '`Area`' %}
{% set col_year       = '`Year at 30 June`' %}
{% set col_population = '`OBS_VALUE`' %}

with source as (

    select * from {{ source('raw', 'statsnz_ta_population') }}

)

select
    `AREA_POPES_SUB_011`                                      as ta_code,
    {{ col_area_name }}                                       as ta_name_raw,
    {{ normalise_place_name(col_area_name) }}                 as ta_name_normalised,
    try_cast(regexp_extract({{ col_year }}, '([0-9]{4})', 1) as int) as population_year,
    try_cast(regexp_replace({{ col_population }}, '[^0-9.]', '') as double) as population
from source
where try_cast(regexp_replace({{ col_population }}, '[^0-9.]', '') as double) is not null
  and `AREA_POPES_SUB_011` rlike '^[0-9]{3}$'     -- TAs only (drops local boards and NZ total)
{%- endif %}
