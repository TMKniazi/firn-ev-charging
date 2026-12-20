{#
  Grain: one Territorial Authority at the snapshot date (31 May 2026).
  The "right places" view: supply vs demand per district, compared with the
  national ratio and the AFIR benchmark. Convenience ratios are precomputed
  here for the map and ranking table; national totals use DAX measures.
#}
with snap as (

    select *
    from {{ ref('mart_supply_demand_by_region_year') }}
    where is_snapshot_year and ta_code <> 'UNK'

),

national as (

    select
        sum(cum_kw_all) / nullif(sum(cum_bev), 0)        as nat_kw_per_bev,
        sum(cum_bev)    / nullif(sum(cum_connectors_all), 0) as nat_bev_per_connector
    from {{ ref('mart_supply_demand_by_region_year') }}
    where is_snapshot_year       -- includes UNK vehicles in the national demand

),

scored as (

    select
        s.ta_code,
        r.ta_name,
        r.centroid_latitude,
        r.centroid_longitude,
        s.population,
        s.cum_bev                                         as bev,
        s.cum_phev                                        as phev,
        s.cum_sites_all                                   as sites,
        s.cum_fast_sites_all                              as fast_sites,
        s.cum_connectors_all                              as connectors,
        s.cum_fast_connectors_all                         as fast_connectors,
        s.cum_kw_all                                      as public_kw,
        -- Headline basis = battery EVs only (1.3 kW per BEV), matching the
        -- national 106% figure. The BEV + PHEV basis is kept alongside.
        s.afir_required_kw_bev_only                       as afir_required_kw,
        s.cum_kw_all - s.afir_required_kw_bev_only        as kw_surplus_vs_afir,
        s.cum_kw_all / nullif(s.afir_required_kw_bev_only, 0) as afir_attainment,
        s.afir_required_kw                                as afir_required_kw_incl_phev,
        s.cum_kw_all / nullif(s.afir_required_kw, 0)      as afir_attainment_incl_phev,
        s.cum_kw_all / nullif(s.cum_bev, 0)               as kw_per_bev,
        s.cum_bev / nullif(s.cum_connectors_all, 0)       as bev_per_connector,
        s.cum_bev * 1000.0 / nullif(s.population, 0)      as bev_per_1000_people,
        s.cum_connectors_all * 10000.0 / nullif(s.population, 0) as connectors_per_10k_people,
        s.cum_fast_sites_all * 1000.0 / nullif(r.land_area_km2, 0) as fast_sites_per_1000_km2,
        (s.cum_kw_all / nullif(s.cum_bev, 0)) / nullif(n.nat_kw_per_bev, 0) as kw_per_bev_vs_national
    from snap s
    join {{ ref('dim_region') }} r on s.ta_code = r.ta_code
    cross join national n

)

select
    *,
    case
        when bev = 0 and sites = 0             then 'No EVs or chargers'
        when bev = 0                           then 'Chargers, no local EVs'
        when afir_attainment >= 1              then 'Meets AFIR benchmark'
        when afir_attainment >= 0.5            then 'Below benchmark'
        else                                        'Well below benchmark'
    end                                                   as supply_status,
    case
        when kw_per_bev_vs_national < 0.75     then 'Under-served vs NZ average'
        when kw_per_bev_vs_national > 1.25     then 'Well served vs NZ average'
        else                                        'Around NZ average'
    end                                                   as relative_status,
    -- low local EV ownership but high charger count usually = travel corridor / tourism
    (bev_per_1000_people < 5 and fast_sites > 0)          as is_likely_corridor_or_tourism
from scored
