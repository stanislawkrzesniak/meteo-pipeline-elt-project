with imgw_stations as (
    select 
        station_id_long,
        location_geog,
        valid_from
    from {{ ref('stg_imgw_stations_scd') }}
),

gios_stations as (
    select 
        station_code,
        location_geog
    from {{ ref('stg_gios_stations') }}
),

stations_distances as (
    select
        i.station_id_long as imgw_station_id_long,
        g.station_code as gios_station_code,
        st_distance(i.location_geog, g.location_geog) as station_to_station_distance,
        i.valid_from
    from imgw_stations i
    cross join gios_stations g
)

select
    imgw_station_id_long,
    gios_station_code,
    station_to_station_distance,
    valid_from,
    rank() over(
        partition by imgw_station_id_long, valid_from
        order by station_to_station_distance asc
    )  as imgw_to_gios_nearest,
    rank() over(
        partition by gios_station_code
        order by station_to_station_distance asc
    )  as gios_to_imgw_nearest
from stations_distances
