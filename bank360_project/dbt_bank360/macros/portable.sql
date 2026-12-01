{# Small adapter-specific helpers. Snowflake is the real target; the default__ versions also run on DuckDB (local tests). #}

{# --- batch number parsed from the RAW file path, e.g. 'batch2/customers_batch2.csv' -> 2 --- #}
{% macro batch_no(column) -%}
    {{ return(adapter.dispatch('batch_no', 'bank360')(column)) }}
{%- endmacro %}
{% macro default__batch_no(column) -%}
    try_cast(regexp_extract({{ column }}, 'batch([0-9]+)[.]csv', 1) as integer)
{%- endmacro %}
{% macro snowflake__batch_no(column) -%}
    try_to_number(regexp_substr({{ column }}, 'batch([0-9]+)[.]csv', 1, 1, 'e', 1))
{%- endmacro %}

{# --- Title Case text --- #}
{% macro proper_case(expr) -%}
    {{ return(adapter.dispatch('proper_case', 'bank360')(expr)) }}
{%- endmacro %}
{% macro default__proper_case(expr) -%}
    array_to_string(list_transform(string_split(lower({{ expr }}), ' '), lambda w: upper(w[1:1]) || w[2:]), ' ')
{%- endmacro %}
{% macro snowflake__proper_case(expr) -%}
    initcap({{ expr }})
{%- endmacro %}

{# --- timestamp + N minutes --- #}
{% macro ts_plus_minutes(column, minutes) -%}
    {{ return(adapter.dispatch('ts_plus_minutes', 'bank360')(column, minutes)) }}
{%- endmacro %}
{% macro default__ts_plus_minutes(column, minutes) -%}
    ({{ column }} + {{ minutes }} * interval 1 minute)
{%- endmacro %}
{% macro snowflake__ts_plus_minutes(column, minutes) -%}
    dateadd(minute, {{ minutes }}, {{ column }})
{%- endmacro %}
