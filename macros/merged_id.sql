{# One id convention for merged records: the new CRM's id when there is one, else the legacy id marked LEG-. #}
{% macro merged_id(new_id_column, legacy_id_column) %}
    coalesce({{ new_id_column }}, 'LEG-' || {{ legacy_id_column }})
{% endmacro %}
