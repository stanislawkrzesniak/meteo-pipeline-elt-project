with source as (
    select * 
    from {{ source('gios', 'gios_metadata_sensors') }}
    where `Kod stanowiska` is not null
), 

cleaned as (
    select 
        trim(`Kod stanowiska`) as sensor_code,
        trim(`Kod stacji`) as station_code,
        trim(`Nazwa stacji`) as station_name,
        trim(`Wskaźnik - kod`) as indicator_code,
        trim(`Wskaźnik`) as indicator_name,
        {{ map_gios_averaging_time('`Czas uśredniania`') }} as averaging_time,
        {{ map_gios_sensor_type('`Typ pomiaru`') }} as measurement_type,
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
        initcap(trim(`Województwo`)) as voivodeship,
        safe.parse_timestamp(
            '%Y-%m-%dT%H:%M:%E*S%Ez', 
            trim(ingested_at)
        ) as ingested_at
    from source
)

select *
from cleaned
qualify row_number() over(
    partition by sensor_code
    order by ingested_at desc
) = 1
