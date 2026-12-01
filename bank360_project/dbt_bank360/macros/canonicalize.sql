{#
  canonicalize(column, ['Retail','Premium','Business'])
  Trims and upper-cases the input, then maps it to the canonical spelling. Anything not in the list becomes NULL,
  which the accepted_values / not_null tests then catch. Handles 'RETAIL', ' retail ', 'Retail' alike.
#}
{% macro canonicalize(column, values) -%}
case upper(trim({{ column }}))
{%- for v in values %}
    when '{{ v | upper }}' then '{{ v }}'
{%- endfor %}
    else null
end
{%- endmacro %}
