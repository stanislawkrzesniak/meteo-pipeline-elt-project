{% macro map_air_quality_level(indicator_code, measurement_value) %}

    {% set query %}
        select 
            pollutant,
            air_quality_index,
            threshold_min
        from {{ ref('air_quality_thresholds') }}
        order by poluttant, threshold_min desc
    {% endset %}

    {% set results = run_query(query) %}

    {% if execute %}
        case {{ indicator_code }}
        {% for pollutant_type, thresholds in results | groupby('poluttant') %}
            when '{{ pollutant_type }}' then
                case
                {% for row in thresholds %}
                    when {{ measurement_value }} >= {{ row.threshold_min}} then '{{ row.air_quality_index}}'
                {% endfor %}
                end    
        {% endfor %}
            else 'Unknown'
        end
    {% endif %}
    
{% endmacro %}