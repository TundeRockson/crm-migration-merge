{# Emails match on trimmed, lower-case text. #}
{% macro normalize_email(column) %}
    nullif(lower(trim({{ column }})), '')
{% endmacro %}
