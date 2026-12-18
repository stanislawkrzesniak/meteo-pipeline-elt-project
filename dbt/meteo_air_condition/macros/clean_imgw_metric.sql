{% macro clean_imgw_metric(value_col, flag_col, alias_prefix, data_type='NUMERIC', zero_on_no_phenomenon=false) %}
    -- 1. Cleared measurement value
    case
        when trim(cast({{ flag_col }} as string)) = '8' then null
        when trim(cast({{ flag_col }} as string)) = '9' then
            {% if zero_on_no_phenomenon %}
                cast(0 as {{ data_type }})
            {% else %}
                null
            {% endif %}
        else safe_cast(replace(trim(cast({{ value_col }} as string)), ',', '.') as {{ data_type }})
    end as {{ alias_prefix }},

    -- 2. Status (like enum)
    case
        when {{ flag_col }} is null or trim(cast({{ flag_col }} as string)) = '' then 'valid'
        when trim(cast({{ flag_col }} as string)) = '8' then 'missing'
        when trim(cast({{ flag_col }} as string)) = '9' then 'no_phenomenon'
        else 'unknown'
    end as {{ alias_prefix }}_status
{% endmacro %}
