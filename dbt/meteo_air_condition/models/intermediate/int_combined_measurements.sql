with imgw_data as (
    select *
    from {{ ref('int_imgw_measurements') }}
),

gios_data as (
    select *
    from {{ ref('int_gios_measurements') }}
),

gios_sensors as (
    select *
    from {{ ref('stg_gios_sensors') }}
),

imgw_gios_station_map as (
    select *
    from {{ ref('int_stations_imgw_gios_map') }}
),

gios_enriched as (
    select
        g.measurement_id,
        g.sensor_code,
        -- Fallback to parsing station_code & indicator from synthetic sensor_code when sensor is no longer in live API
        coalesce(s.station_code, split(g.sensor_code, '-')[safe_offset(0)]) as gios_station_code,
        coalesce(s.indicator_code, split(g.sensor_code, '-')[safe_offset(1)]) as indicator_code,
        coalesce(s.averaging_time, split(g.sensor_code, '-')[safe_offset(2)]) as averaging_time,
        g.measurement_value,
        g.measured_at
    from gios_data as g
    left join gios_sensors as s
        on g.sensor_code = s.sensor_code
),

concatenated as (
    select 
        g.measurement_id,
        g.sensor_code,
        g.gios_station_code,
        g.indicator_code,
        g.averaging_time,
        g.measurement_value,
        g.measured_at,
        m.imgw_station_id_long,
        m.imgw_station_sk,
        i.station_name as imgw_station_name,
        m.distance_m as gios_to_imgw_distance_m,
        i.cloudiness,
        i.wind_direction_deg,
        i.wind_speed_ms,
        i.temperature_c,
        i.relative_humidity_pct,
        i.pressure_sea_level_hpa,
        i.precipitation_24h_mm
    from gios_enriched as g
    left join imgw_gios_station_map as m
        on m.gios_station_code = g.gios_station_code
        and cast(g.measured_at as date) between m.valid_from and m.valid_to 
    left join imgw_data as i
        on g.measured_at = i.measured_at
        and m.imgw_station_id_long = i.station_id_long
)

select *
from concatenated
