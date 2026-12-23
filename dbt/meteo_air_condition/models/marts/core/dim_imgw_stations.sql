with imgw_stations as (
    select *
    from {{ ref('int_imgw_stations') }}
)

select 
    imgw_station_sk,
    station_id_long,
    station_id,
    station_name,
    station_type,
    st_y(location_geog) as latitude,
    st_x(location_geog) as longitude,
    location_geog,
    elevation_m,
    valid_from,
    valid_to 
from imgw_stations