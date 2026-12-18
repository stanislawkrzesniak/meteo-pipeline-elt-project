with stations as (
    select 
        station_code,
        old_station_codes
    from {{ ref('stg_gios_stations') }}
),

mapped_codes as (
    -- 1. All codes unnested from list
    select
        s.station_code,
        trim(old_code) as legacy_station_code
    from stations as s
    cross join unnest(split(s.old_station_codes, ',')) as old_code
    where nullif(trim(old_code), '') is not null

    union distinct

    -- 2. Actual station_code mapped on itself
    select
        station_code as current_station_code,
        station_code as legacy_station_code
    from stations
)

select *
from mapped_codes
