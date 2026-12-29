{# Organization names match ignoring case, punctuation and common legal suffixes. #}
{% macro normalize_name(column) %}
    trim(regexp_replace(
        regexp_replace(lower({{ column }}), '\b(inc|llc|ltd|co)\b\.?', '', 'g'),
        '[^a-z0-9]+', ' ', 'g'
    ))
{% endmacro %}
