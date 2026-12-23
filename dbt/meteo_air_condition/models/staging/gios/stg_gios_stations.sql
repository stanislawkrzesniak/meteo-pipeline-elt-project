with source as (
    select * 
    from {{ source('gios', 'gios_metadata_stations')}}
    where `Kod stacji` is not null
), 

cleaned as (
    select 
        trim(`Kod stacji`) as station_code,
        nullif(trim(`Kod międzynarodowy`), '') as international_station_code,
        trim(`Nazwa stacji`) as station_name,
        nullif(trim(`Stary Kod stacji __o ile inny od aktualnego_`), '') as old_station_codes,    
        safe.parse_date(
            '%Y-%m-%d',
            left(trim(`Data uruchomienia`), 10)
        ) as opened_at,
        safe.parse_date(
            '%Y-%m-%d',
            coalesce(
                left(nullif(trim(`Data zamknięcia`), ''), 10),
                '9999-12-31'
            )
        ) as closed_at,
        {{ map_gios_station_type('`Typ stacji`') }} as station_type,
        {{ map_gios_area_type('`Typ obszaru`') }} as area_type,
        {{ map_gios_station_kind('`Rodzaj stacji`') }} as station_kind,
        initcap(trim(`Województwo`)) as voivodeship,
        initcap(trim(`Miejscowość`)) as town,
        trim(`Adres`) as address,
        safe.st_geogpoint(
            nullif(nullif(safe_cast(replace(trim(`WGS84 λ E`), ',', '.') as float64), -999), 0),
            nullif(nullif(safe_cast(replace(trim(`WGS84 φ N`), ',', '.') as float64), -999), 0)
        ) as location_geog,
        safe.parse_timestamp(
            '%Y-%m-%dT%H:%M:%E*S%Ez', 
            trim(ingested_at)
        ) as ingested_at
    from source

)

select *
from cleaned
qualify row_number() over(
    partition by station_code
    order by ingested_at desc
) = 1
