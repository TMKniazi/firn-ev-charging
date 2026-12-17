-- The supply/demand mart must add up to the fact tables in the snapshot year.
with mart as (
    select sum(cum_bev) as bev, sum(cum_sites_all) as sites, sum(cum_kw_all) as kw
    from {{ ref('mart_supply_demand_by_region_year') }}
    where is_snapshot_year
),
veh as (
    select count_if(powertrain = 'BEV' and is_light_vehicle) as bev
    from {{ ref('fct_vehicle_registrations') }}
),
sta as (
    select count(*) as sites, sum(total_kw_operative) as kw
    from {{ ref('fct_charging_stations') }}
)
select *
from mart, veh, sta
where mart.bev <> veh.bev
   or mart.sites <> sta.sites
   or abs(mart.kw - sta.kw) > 0.01
