with source as (
    select *
    from {{ ref('imgw_stations_scd') }}
    where station_id is not null
        and station_id_long is not null
        and valid_from is not null
),

cleaned as (
    select 
        trim(cast(station_id as string)) as station_id,
        trim(cast(station_id_long as string)) as station_id_long,
        initcap(trim(station_name)) as station_name,
        case lower(trim(station_type))
            when 'klimatologiczna' then 'climatological'
            when 'synoptyczna' then 'synoptic'
            else 'unknown'
        end as station_type,
        safe.st_geogpoint(
            nullif(longitude, 0),
            nullif(latitude, 0)
        ) as location_geog,
        elevation_m,
        valid_from,
        coalesce(
            valid_to,
            date '9999-12-31'
        ) as valid_to
    from source
)

select *
from cleaned
