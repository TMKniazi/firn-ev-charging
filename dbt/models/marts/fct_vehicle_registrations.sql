{# Grain: one in-scope vehicle (BEV / PHEV / HEV / FCEV), first NZ registration 2015 - May 2026. #}
select
    vehicle_id,
    ta_code,
    first_reg_year                 as registration_year,
    first_reg_month_start          as registration_month,
    powertrain,
    plugs_in,
    is_light_vehicle,
    vehicle_type,
    vehicle_usage,
    make,
    model,
    vehicle_year,
    import_status,
    dq_is_possible_duplicate,
    dq_is_conflicting_id,
    dq_is_tla_filled_from_postcode,
    ta_code = 'UNK'                as dq_is_location_unknown
from {{ ref('int_vehicles_classified') }}
where is_in_scope
