with source as (
    select 
        *
    from {{ source('gios', 'air_quality_gios_historical') }}
    where lower(plik_zrodlowy) not like '%depozycja%'
      and kod_stacji is not null 
      and czas_pomiaru is not null
),

valid_rows as (
    select 
        czas_pomiaru,
        kod_stacji,
        kod_stanowiska,
        wskaznik,
        czas_usredniania,
        jednostka,
        wartosc,
        plik_zrodlowy,
        ingested_at
    from source
    where trim(kod_stacji) != 'LbKra' 
), 

-- Fixed wrongly parsed data in source for one station LbKra
shifted_rows as (
    select 
        czas_pomiaru,
        concat(kod_stacji, '-', wskaznik) as kod_stacji,
        kod_stanowiska,
        SPLIT(czas_usredniania, '-')[safe_offset(0)] as wskaznik, 
        SPLIT(czas_usredniania, '-')[safe_offset(1)] as czas_usredniania,
        jednostka,
        wartosc,
        plik_zrodlowy,
        ingested_at
    from source
    where trim(kod_stacji) = 'LbKra' 
),

unioned as (
    select * from valid_rows
    union all
    select * from shifted_rows
),

casted as (
    select 
        trim(kod_stacji) as station_code,
        trim(kod_stanowiska) as sensor_code,
        nullif(
            case
                when wskaznik is null or lower(trim(wskaznik)) in ('jest', '') 
                    then regexp_extract(plik_zrodlowy, r'^[^_]*_(.*)_[^_]*$')
                else trim(wskaznik)
            end,
            ''
        ) as indicator_code, 
        {{ map_gios_averaging_time('czas_usredniania') }} as averaging_time,
        trim(jednostka) as unit,
        trim(plik_zrodlowy) as source_file,
        safe_cast(trim(wartosc) as numeric) as measurement_value,
        timestamp_trunc(
            safe.parse_timestamp(
                '%Y-%m-%d %H:%M:%E*S',
                trim(czas_pomiaru),
                'UTC'
            ),
            hour 
        )as measured_at,
        ingested_at
    from unioned
),

cleaned as (
    select *
    from casted 
    where measured_at is not null
      and indicator_code is not null
)

select 
    *
from cleaned
{{ filter_dev_date_range() }}
qualify row_number() over(
    partition by station_code, measured_at, indicator_code, averaging_time
    order by ingested_at desc
) = 1
