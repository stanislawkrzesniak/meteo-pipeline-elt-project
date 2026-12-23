with imgw_stations as (
    select *
    from {{ ref('stg_imgw_stations_scd') }}
),

select 
    {{ dbt_utils.generate_surrogate_key(['station_id_long', 'valid_from']) }} as imgw_station_sk,
    station_id_long,
    station_id,
    station_name,
    station_type,
    location_geog,
    elevation_m,
    valid_from,
    valid_to
from imgw_stations
where station_type = 'synoptic'