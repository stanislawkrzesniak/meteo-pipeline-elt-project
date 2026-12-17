{% macro map_gios_station_type(column_name) %}
    case lower(trim({{ column_name }}))
        when '' then null
        when 'brak danych' then null
        when 'tło' then 'background'
        when 'komunikacyjna' then 'traffic'
        when 'przemysłowa' then 'industrial'
        else lower(trim({{ column_name }}))
    end
{% endmacro %}

{% macro map_gios_area_type(column_name) %}
    case lower(trim({{ column_name }}))
        when '' then null
        when 'brak danych' then null
        when 'miejski' then 'urban'
        when 'podmiejski' then 'suburban'
        when 'pozamiejski' then 'rural'
        else lower(trim({{ column_name }}))
    end
{% endmacro %}

{% macro map_gios_station_kind(column_name) %}
    case lower(trim({{ column_name }}))
        when '' then null
        when 'brak danych' then null
        when 'kontenerowa stacjonarna' then 'stationary_container'
        when 'mobilna' then 'mobile'
        when 'rozproszona' then 'distributed'
        when 'w budynku' then 'indoor'
        when 'wolnostojący pobornik pyłu' then 'freestanding_dust_sampler'
        else lower(trim({{ column_name }}))
    end
{% endmacro %}

{% macro map_gios_averaging_time(column_name) %}
    case lower(trim({{ column_name }}))
        when '' then null
        when 'brak danych' then null
        when '1-godzinny' then '1h'
        when '1g' then '1h'
        when '24-godzinny' then '24h'
        when '24g' then '24h'
        when '2-tygodniowy' then '2w'
        when 'miesięczny' then '1m'
        else lower(trim({{ column_name }}))
    end
{% endmacro %}


{% macro map_gios_sensor_type(column_name) %}
    case lower(trim({{ column_name }}))
        when '' then null
        when 'brak danych' then null
        when 'automatyczny' then 'automatic'
        when 'manualny' then 'manual'
        else lower(trim({{ column_name }}))
    end
{% endmacro %}
