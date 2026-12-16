{% macro clean_imgw_metric(value_col, flag_col, alias_prefix, data_type='FLOAT64', zero_on_no_phenomenon=false) %}
    -- 1. Oczyszczona wartość pomiaru
    case
        when trim(cast({{ flag_col }} as string)) = '8' then null
        when trim(cast({{ flag_col }} as string)) = '9' then
            {% if zero_on_no_phenomenon %}
                cast(0 as {{ data_type }})
            {% else %}
                null
            {% endif %}
        else safe_cast(trim(cast({{ value_col }} as string)) as {{ data_type }})
    end as {{ alias_prefix }},

    -- 2. Status (odpowiednik enuma)
    case
        when {{ flag_col }} is null or trim(cast({{ flag_col }} as string)) = '' then 'VALID'
        when trim(cast({{ flag_col }} as string)) = '8' then 'MISSING'
        when trim(cast({{ flag_col }} as string)) = '9' then 'NO_PHENOMENON'
        else 'UNKNOWN'
    end as {{ alias_prefix }}_status
{% endmacro %}
