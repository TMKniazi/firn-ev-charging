{%- set snap_year = var('snapshot_date')[0:4] | int -%}
select
    year,
    year = {{ snap_year }}                                  as is_partial_year,
    case when year = {{ snap_year }}
         then '{{ snap_year }} (to {{ var("snapshot_date")[5:7] }}/{{ snap_year }})'
         else cast(year as string) end                       as year_label
from (select explode(sequence({{ var('analysis_start_year') }}, {{ snap_year }})) as year)
