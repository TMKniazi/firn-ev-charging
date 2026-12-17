{#
  Grain: Territorial Authority x year (2015 .. 2026).
  Holds ADDITIVE quantities only (counts, kW, population). Ratios are DAX
  measures so they re-aggregate correctly at national level.

  Stations with no operational date cannot be placed on the timeline: they are
  excluded from *_dated columns and added in the snapshot year only (*_all).
#}
{%- set snap_year = var('snapshot_date')[0:4] | int -%}

with spine as (

    select r.ta_code, y.year
    from {{ ref('dim_region') }} r
    cross join {{ ref('dim_year') }} y

),

vehicles as (

    select
        ta_code,
        registration_year                                              as year,
        count_if(powertrain = 'BEV'  and is_light_vehicle)             as new_bev,
        count_if(powertrain = 'PHEV' and is_light_vehicle)             as new_phev,
        count_if(powertrain = 'HEV'  and is_light_vehicle)             as new_hev,
        count_if(plugs_in and not is_light_vehicle)                    as new_plugin_other_types
    from {{ ref('fct_vehicle_registrations') }}
    group by all

),

stations_dated as (

    select
        ta_code,
        trend_year                                                     as year,
        count(*)                                                       as new_sites,
        count_if(is_fast_station)                                      as new_fast_sites,
        sum(connectors_operative)                                      as new_connectors,
        sum(fast_connectors_operative)                                 as new_fast_connectors,
        sum(total_kw_operative)                                        as new_kw
    from {{ ref('fct_charging_stations') }}
    where trend_year is not null
    group by all

),

stations_undated as (

    select
        ta_code,
        count(*)                        as undated_sites,
        count_if(is_fast_station)       as undated_fast_sites,
        sum(connectors_operative)       as undated_connectors,
        sum(fast_connectors_operative)  as undated_fast_connectors,
        sum(total_kw_operative)         as undated_kw
    from {{ ref('fct_charging_stations') }}
    where trend_year is null
    group by all

),

benchmarks as (

    select
        max(case when benchmark_id = 'AFIR_BEV_KW'  then benchmark_value end) as kw_per_bev,
        max(case when benchmark_id = 'AFIR_PHEV_KW' then benchmark_value end) as kw_per_phev
    from {{ ref('charging_benchmarks') }}

),

combined as (

    select
        s.ta_code,
        s.year,
        coalesce(v.new_bev, 0)               as new_bev,
        coalesce(v.new_phev, 0)              as new_phev,
        coalesce(v.new_hev, 0)               as new_hev,
        coalesce(d.new_sites, 0)             as new_sites_dated,
        coalesce(d.new_fast_sites, 0)        as new_fast_sites_dated,
        coalesce(d.new_connectors, 0)        as new_connectors_dated,
        coalesce(d.new_fast_connectors, 0)   as new_fast_connectors_dated,
        coalesce(d.new_kw, 0)                as new_kw_dated
    from spine s
    left join vehicles v        on s.ta_code = v.ta_code and s.year = v.year
    left join stations_dated d  on s.ta_code = d.ta_code and s.year = d.year

),

cumulative as (

    select
        *,
        {%- for c in ['bev', 'phev', 'hev', 'sites_dated', 'fast_sites_dated',
                      'connectors_dated', 'fast_connectors_dated', 'kw_dated'] %}
        sum(new_{{ c }}) over (partition by ta_code order by year
                               rows between unbounded preceding and current row) as cum_{{ c }}{{ "," if not loop.last }}
        {%- endfor %}
    from combined

)

select
    c.*,
    -- snapshot year includes stations with unknown opening date
    {%- for m in ['sites', 'fast_sites', 'connectors', 'fast_connectors', 'kw'] %}
    c.cum_{{ m }}_dated + case when c.year = {{ snap_year }}
                               then coalesce(u.undated_{{ m }}, 0) else 0 end   as cum_{{ m }}_all,
    {%- endfor %}
    p.population,
    coalesce(p.is_carried_forward, false)                                       as is_population_carried_forward,
    -- AFIR required public kW = 1.3 kW per BEV + 0.8 kW per PHEV
    c.cum_bev * b.kw_per_bev + c.cum_phev * b.kw_per_phev                       as afir_required_kw,
    c.cum_bev * b.kw_per_bev                                                    as afir_required_kw_bev_only,
    c.year = {{ snap_year }}                                                    as is_snapshot_year
from cumulative c
left join stations_undated u                       on c.ta_code = u.ta_code
left join {{ ref('int_region_population_by_year') }} p
                                                   on c.ta_code = p.ta_code and c.year = p.year
cross join benchmarks b
