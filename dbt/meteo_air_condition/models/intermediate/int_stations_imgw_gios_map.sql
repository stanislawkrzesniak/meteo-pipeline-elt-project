with imgw_stations as (
    select 
        imgw_station_sk,
        station_id_long,
        location_geog,
        valid_from,
        valid_to
    from {{ ref('int_imgw_stations') }}
),

gios_stations as (
    select 
        station_code,
        location_geog,
        opened_at,
        closed_at
    from {{ ref('stg_gios_stations') }}
),

change_points as (
    select valid_from as change_date
    from imgw_stations

    union distinct

    select valid_to as change_date
    from imgw_stations
    where valid_to < '9999-12-31'

    union distinct

    select opened_at as change_date
    from gios_stations

    union distinct

    select closed_at as change_date
    from gios_stations
    where closed_at < '9999-12-31'
),

time_periods as (
    SELECT
        change_date as valid_from,
        coalesce(
            lead(change_date) over (order by change_date asc),
            date '9999-12-31'
        )as valid_to
    FROM change_points
),

stations_distances as (
    select 
        g.station_code as gios_station_code,
        i.imgw_station_sk,
        i.station_id_long as imgw_station_id_long,
        st_distance(i.location_geog, g.location_geog) as distance_m,
        t.valid_from,
        t.valid_to
    from gios_stations as g
    cross join imgw_stations as i
    inner join time_periods as t 
        on i.valid_from <= t.valid_from
            and i.valid_to >= t.valid_to
            and g.opened_at <= t.valid_from
            and g.closed_at >= t.valid_to
    where g.location_geog is not null
      and i.location_geog is not null
    qualify row_number() over(
        partition by gios_station_code, valid_from
        order by distance_m asc, imgw_station_id_long asc
    ) = 1
),

with_lag as (
    select 
        *,
        lag(imgw_station_sk) over(
            partition by gios_station_code 
            order by valid_from asc
        ) as prev_imgw_sk,
        lag(valid_to) over(
            partition by gios_station_code 
            order by valid_from asc
        ) as prev_valid_to
    from stations_distances
),

with_change_flag  as (
    select 
        gios_station_code,
        imgw_station_sk,
        imgw_station_id_long,
        distance_m,
        valid_from,
        valid_to,
        case 
            when imgw_station_sk = prev_imgw_sk
                and prev_valid_to + interval 1 day = valid_from 
            then 0
            else 1
        end as is_new_island
    from with_lag
),

with_island_id as (
    select 
        gios_station_code,
        imgw_station_sk,
        imgw_station_id_long,
        distance_m,
        valid_from,
        valid_to,
        sum(is_new_island) over(
            partition by gios_station_code 
            order by valid_from asc
            rows between unbounded preceding and current row
        ) as group_id
    from with_change_flag
),

compacted as (
    select 
        gios_station_code,
        any_value(imgw_station_sk) as imgw_station_sk,
        any_value(imgw_station_id_long) as imgw_station_id_long,
        any_value(distance_m) as distance_m,
        min(valid_from) as valid_from,
        max(valid_to) as valid_to,
    from with_island_id 
    group by gios_station_code, group_id
)

select 
    gios_station_code,
    imgw_station_id_long,
    distance_m,
    valid_from,
    valid_to
from compacted
