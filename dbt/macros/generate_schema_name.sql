{#
  Environment-aware schema naming.
  - prod target  -> staging / intermediate / marts      (what Power BI reads)
  - any other    -> <dev schema>_staging, <dev schema>_marts ...
  Same code, different target: this is how dev is isolated from prod.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- set default_schema = target.schema -%}
    {%- if custom_schema_name is none -%}
        {{ default_schema }}
    {%- elif target.name == 'prod' -%}
        {{ custom_schema_name | trim }}
    {%- else -%}
        {{ default_schema }}_{{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
