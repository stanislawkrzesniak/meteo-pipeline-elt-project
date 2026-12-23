with air_quality_weather as (
    select *
    from {{ ref('int_combined_measurements') }}
)

select 
    measurement_id,
    sensor_code,
    gios_station_code,
    cast(format_timestamp('%Y%m%d', measured_at, 'Europe/Warsaw') as int64) as date_key,
    extract(hour from measured_at at time zone 'Europe/Warsaw') as hour_key,
    imgw_station_sk,
    gios_to_imgw_distance_m,
    measurement_value,
    cloudiness,
    wind_direction_deg,
    wind_speed_ms,
    temperature_c,
    relative_humidity_pct,
    pressure_sea_level_hpa,
    case
        when extract(hour from measured_at) = 6 then precipitation_24h_mm
        else null
    end as precipitation_24h_mm,
    measured_at as measured_at_utc,
    datetime(measured_at, 'Europe/Warsaw') as measured_at_local
from air_quality_weather
