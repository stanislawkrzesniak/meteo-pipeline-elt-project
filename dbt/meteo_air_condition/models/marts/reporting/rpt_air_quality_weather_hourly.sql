with measurements as  (
    select *
    from {{ ref('fct_air_quality_weather_hourly') }}
),

gios_sensors as (
    select *
    from {{ ref('dim_gios_sensors') }}
),

gios_stations as (
    select *
    from {{ ref('dim_gios_stations') }}
),

imgw_stations as (
    select *
    from {{ ref('dim_imgw_stations') }}
),

dim_date as (
    select *
    from {{ ref('dim_date') }}
),

dim_time as (
    select *
    from {{ ref('dim_time') }}
),

obt as (
    select 
        m.measurement_id,
        m.sensor_code,
        m.gios_station_code,
        m.date_key,
        m.hour_key,
        m.imgw_station_sk,
        m.gios_to_imgw_distance_m,
        m.measurement_value,
        m.cloudiness,
        m.wind_direction_deg,
        m.wind_speed_ms,
        m.temperature_c,
        m.relative_humidity_pct,
        m.pressure_sea_level_hpa,
        m.precipitation_24h_mm,
        m.measured_at_utc,
        m.measured_at_local,
        sn.indicator_code,
        sn.indicator_name,
        sn.averaging_time,
        sn.measurement_type,
        sn.is_active as is_active_sensor,
        sn.opened_at as sensor_opened_at,
        sn.closed_at as sensor_closed_at,
        gst.international_station_code,
        gst.station_name as gios_station_name,   
        gst.station_type as gios_station_type,
        gst.area_type,
        gst.station_kind,
        gst.voivodeship,
        gst.town,
        gst.address,
        gst.latitude as gios_latitude,
        gst.longitude as gios_longitude,
        gst.is_active as is_active_gios_station,
        gst.opened_at as gios_station_opened_at,
        gst.closed_at as gios_station_closed_at,
        ist.station_id_long as imgw_station_id_long,
        ist.station_id as imgw_station_id,
        ist.station_name as imgw_station_name,
        ist.station_type as imgw_station_type,
        ist.latitude as imgw_latitude,
        ist.longitude as imgw_longitude,
        ist.elevation_m as imgw_station_elevation_m,
        ist.valid_from as imgw_station_opened_at,
        ist.valid_to as imgw_station_closed_at,
        dd.date_day,
        dd.prior_date_day,
        dd.next_date_day,
        dd.year_number,
        dd.year_start_date,
        dd.year_end_date,
        dd.month_of_year,
        dd.month_name, 
        dd.year_month,
        dd.month_start_date,
        dd.month_end_date,
        dd.iso_week_of_year,
        dd.week_start_date,
        dd.week_end_date,
        dd.day_of_year,
        dd.day_of_month,
        dd.day_of_week_iso,
        dd.day_name,
        dd.meteorological_season_number,
        dd.meteorological_season,
        dd.astronomical_season,
        dd.is_weekend,
        dd.is_weekday,
        dd.is_current_day,
        dd.is_current_month,
        dd.is_current_year,
        dd.is_heating_season,
        dt.time_of_day,
        dt.hour_label,
        dt.hour_interval_label,
        dt.day_part,
        dt.is_traffic_rush_hour,
        dt.is_evening_heating_peak,
        dt.is_solar_daytime
    from measurements m
    inner join gios_sensors sn
        on m.sensor_code = sn.sensor_code
    inner join gios_stations gst
        on m.gios_station_code = gst.station_code
    inner join imgw_stations ist
        on m.imgw_station_sk = ist.imgw_station_sk
    inner join dim_date dd
        on m.date_key = dd.date_key
    inner join dim_time dt
        on m.hour_key = dt.hour_key
)

select *
from obt
