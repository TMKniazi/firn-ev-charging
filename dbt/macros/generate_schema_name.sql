{#
  Environment-aware schema naming.
  - production  -> staging / intermediate / marts      (what Power BI reads)
  - development -> <dev schema>_staging, <dev schema>_marts ...
  Same code, different environment: this is how dev is isolated from prod.

  Production is recognised by target name 'prod' (dbt Core / older dbt Cloud)
  OR by the profile's schema being 'prod' (dbt Cloud connection profiles, which
  have no target-name field).
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- set default_schema = target.schema -%}
    {%- set is_prod = target.name == 'prod' or target.schema == 'prod' -%}
    {%- if custom_schema_name is none -%}
        {{ default_schema }}
    {%- elif is_prod -%}
        {{ custom_schema_name | trim }}
    {%- else -%}
        {{ default_schema }}_{{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
