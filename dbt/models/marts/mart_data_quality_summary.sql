{#
  One row per data-quality check: rows affected and how it was handled.
  Feeds the dashboard's "About the data" page and docs/data_quality_log.md,
  so the log's numbers come from the pipeline, not from hand counting.
#}
{%- set checks = [
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_malformed_row',          'Malformed CSV row',                          'Flagged; kept if parsable'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_missing_id',             'Missing / non-numeric OBJECTID',             'Excluded'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_exact_duplicate',        'Exact duplicate row',                        'Excluded'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_conflicting_id',         'Same OBJECTID, different content',           'Accepted and flagged'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_possible_duplicate',     'Identical on all 39 attributes, different OBJECTID', 'Excluded (likely duplicate)'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_invalid_reg_date',       'Invalid first registration year/month',      'Excluded'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_before_window',          'First registered before 2015',               'Excluded'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_after_snapshot',         'First registered after snapshot date',       'Excluded'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_missing_tla',            'Missing TLA (location)',                     'Filled from postcode where possible; rest Unknown region'),
  ('Vehicle register', 'stg_mvr__vehicles', 'dq_is_missing_motive_power',   'Missing motive power',                       'Excluded'),
  ('Vehicle register', 'int_vehicles_classified', 'dq_is_unmapped_motive_power', 'Motive power not in mapping seed',     'Excluded; seed updated where valid'),
  ('Vehicle register', 'int_vehicles_classified', 'dq_is_tla_filled_from_postcode', 'Missing TLA recovered from postcode', 'Fixed'),
  ('Vehicle register', 'int_vehicles_classified', 'dq_is_unmatched_tla',    'TLA name not matched to Stats NZ TA',        'Kept nationally as Unknown region'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_missing_coords',      'Missing coordinates',                        'Excluded'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_outside_nz',          'Coordinates outside NZ',                     'Excluded'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_latlon_swapped_fixed','Latitude/longitude swapped',                 'Fixed (swapped back)'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_duplicate',           'Duplicate station (same name within ~11 m)', 'Excluded'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_missing_operational_date', 'Missing first operational date',     'Kept in current totals; not on trend'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_future_operational_date',  'Operational date after snapshot',    'Date set to unknown; station kept'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_missing_connectors',  'No connector list',                          'Kept; reported connector count used'),
  ('EV Roam',          'stg_evroam__stations', 'dq_is_colocated_listing',   'Different listing within ~30 m',             'Accepted and flagged (possible double count)'),
  ('EV Roam',          'stg_evroam__connectors', 'dq_is_current_type_corrected', 'AC/DC label contradicts plug type',     'Fixed from plug type'),
  ('EV Roam',          'stg_evroam__connectors', 'dq_is_kw_capped',         'Type 1 plug rated above 7.4 kW',             'Fixed (capped at 7.4 kW)'),
  ('EV Roam',          'stg_evroam__connectors', 'dq_is_dc_kw_low',         'DC connector below 20 kW',                   'Accepted and flagged; not counted as fast'),
  ('EV Roam',          'stg_evroam__connectors', 'dq_is_status_unknown',    'Connector status Unknown',                   'Excluded from supply'),
  ('EV Roam',          'int_stations_located', 'dq_is_connector_count_mismatch', 'numberOfConnectors disagrees with list', 'Fixed (itemised list used)'),
  ('EV Roam',          'stg_evroam__connectors', 'dq_is_invalid_kw',        'Connector kW missing, zero or negative',     'Excluded from kW; connectors counted'),
  ('EV Roam',          'stg_evroam__connectors', 'dq_is_implausible_high_kw', 'Connector kW above 400',                 'Excluded from kW and fast count'),
  ('EV Roam',          'stg_evroam__connectors', 'dq_is_ac_kw_too_high',    'AC connector above 43 kW',                   'Accepted and flagged'),
  ('EV Roam',          'stg_evroam__connectors', 'is_not_operative',        'Connector inoperative or status unknown',    'Excluded from supply'),
  ('EV Roam',          'int_stations_located', 'dq_is_far_from_any_ta',     'Station >5 km outside every TA boundary',    'Assigned to nearest TA; flagged'),
  ('Stats NZ',         'int_regions',          'dq_is_missing_population',  'TA with no population match',                'Per-capita ratios blank for that TA')
] -%}

{%- for dataset, model, flag, description, handling in checks %}
select
    '{{ dataset }}'                         as dataset,
    '{{ model }}'                           as model_name,
    '{{ flag }}'                            as check_flag,
    '{{ description }}'                     as check_description,
    '{{ handling }}'                        as handling,
    count_if({{ flag }})                    as rows_affected,
    count(*)                                as rows_checked,
    round(100.0 * count_if({{ flag }}) / nullif(count(*), 0), 3) as pct_affected
from {{ ref(model) }}
{% if not loop.last %}union all{% endif %}
{%- endfor %}
