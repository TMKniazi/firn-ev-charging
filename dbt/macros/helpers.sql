{# Upper-case, trim, collapse whitespace. #}
{% macro clean_text(col) -%}
    nullif(upper(trim(regexp_replace({{ col }}, '\\s+', ' '))), '')
{%- endmacro %}

{#
  Normalise a NZ place name so the register's TLA, Stats NZ names and the
  override seed can be joined: strip macrons, punctuation and council suffixes.
  e.g. 'Christchurch City' -> 'CHRISTCHURCH', 'Ōtorohanga District' -> 'OTOROHANGA'
#}
{% macro normalise_place_name(col) -%}
    nullif(trim(regexp_replace(
        regexp_replace(
            translate(upper(trim({{ col }})), 'ĀĒĪŌŪāēīōū', 'AEIOUAEIOU'),
            '[^A-Z ]', ' '),
        '\\s+(DISTRICT|CITY|COUNCIL|TERRITORY)\\b|\\s+', ' ')), '')
{%- endmacro %}

{#
  EV Roam records may be GeoJSON features (fields under properties) or flat
  objects. Read a field from either place so the model works for both.
#}
{% macro evroam_field(name, type='string') -%}
    coalesce(record:properties.{{ name }}, record:{{ name }})::{{ type }}
{%- endmacro %}

{# Parse a timestamp that may be epoch milliseconds (ArcGIS) or an ISO string. #}
{% macro parse_flexible_timestamp(expr) -%}
    case
        when try_cast({{ expr }} as bigint) > 100000000000
            then timestamp_millis(try_cast({{ expr }} as bigint))
        else coalesce(
            try_to_timestamp({{ expr }}, 'd/M/yyyy'),   -- EV Roam format, e.g. 6/02/2016
            try_to_timestamp({{ expr }}),
            try_to_timestamp({{ expr }}, 'yyyy-MM-dd HH:mm:ss'))
    end
{%- endmacro %}

{# Point inside one of the NZ bounding boxes? #}
{% macro in_nz_bbox(lat, lon) -%}
    {%- set m = var('nz_mainland_bbox') -%}
    {%- set c = var('nz_chatham_bbox') -%}
    (
      ({{ lat }} between {{ m.min_lat }} and {{ m.max_lat }}
        and {{ lon }} between {{ m.min_lon }} and {{ m.max_lon }})
      or
      ({{ lat }} between {{ c.min_lat }} and {{ c.max_lat }}
        and {{ lon }} between {{ c.min_lon }} and {{ c.max_lon }})
    )
{%- endmacro %}
