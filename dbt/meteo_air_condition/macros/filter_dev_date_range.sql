{% macro filter_dev_date_range(column_name='measured_at') %}
    {% if target.name == 'dev' %}
        where {{ column_name }} >= timestamp("{{ var('dev_start_date') }}")
          and {{ column_name }} < timestamp("{{ var('dev_end_date') }}")
    {% endif %}
{% endmacro %}
