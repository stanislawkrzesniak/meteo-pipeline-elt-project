with gios_stations as (
    select * 
    from {{ ref('stg_gios_stations') }}
),

select 
    station_code,
    coalesce(international_station_code, 'unknown') as international_station_code,
    station_name,   
    station_type,
    area_type,
    station_kind,
    voivodeship,
    town,
    address,    
    st_y(location_geog) as latitude,
    st_x(location_geog) as longitude,
    location_geog,
    closed_at = date '9999-12-31' as is_active,
    opened_at,
    closed_at
from gios_stations
