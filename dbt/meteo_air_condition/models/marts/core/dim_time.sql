{{
    config(
        materialized='table'
    )
}}

with hours_spine as (
    select
        hour_number
    from
        unnest(generate_array(0, 23)) as hour_number
)

select
    -- 1. Primary Key
    hour_number as hour_key,

    -- 2. Base Time & Labels
    time(hour_number, 0, 0) as time_of_day,
    format('%02d:00', hour_number) as hour_label,
    concat(format('%02d:00', hour_number), ' - ', format('%02d:59', hour_number)) as hour_interval_label,

    -- 3. Domain Attributes
    case
        when hour_number between 6 and 11 then 'Morning'
        when hour_number between 12 and 17 then 'Afternoon'
        when hour_number between 18 and 22 then 'Evening'
        else 'Night'
    end as day_part,

    -- 4. Booleans
    hour_number between 7 and 9 or hour_number between 16 and 19 as is_traffic_rush_hour,
    hour_number between 18 and 23 as is_evening_heating_peak,
    hour_number between 6 and 18 as is_solar_daytime,

    -- 5. Metadata
    current_timestamp() as _dbt_updated_at

from hours_spine
