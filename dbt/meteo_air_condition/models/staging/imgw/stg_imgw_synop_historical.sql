with source as (
    select * from {{ source('imgw', 'imgw_synop_csv')}}
    where kod_stacji is not null
      and rok is not null
      and miesiac is not null
      and dzien is not null
      and godzina is not null
),

casted as (
    select
        trim(kod_stacji) as station_id_long,
        initcap(trim(nazwa_stacji)) as station_name,
        safe.parse_timestamp(
            '%Y-%m-%d %H:%M:%S',
            concat(
                trim(rok), '-',
                lpad(trim(miesiac), 2, '0'), '-',
                lpad(trim(dzien), 2, '0'), ' ',
                lpad(trim(godzina), 2, '0'),
                ':00:00'
            ),
            'UTC'
        ) as measured_at,
        {{ clean_imgw_metric('zachmurzenie_ogolne', 'status_zachmurzenie_ogolne', 'cloudiness', 'INT64', zero_on_no_phenomenon=true) }},
        {{ clean_imgw_metric('kierunek_wiatru', 'status_kierunek_wiatru', 'wind_direction_deg', 'INT64') }},
        {{ clean_imgw_metric('predkosc_wiatru', 'status_predkosc_wiatru', 'wind_speed_ms', zero_on_no_phenomenon=true) }},
        {{ clean_imgw_metric('temperatura', 'status_temperatura', 'temperature_c') }},
        {{ clean_imgw_metric('wilgotnosc_wzgledna', 'status_wilgotnosc_wzgledna', 'relative_humidity_pct') }},
        {{ clean_imgw_metric('cisnienie_stacja', 'status_cisnienie_stacja', 'absolute_pressure_hpa') }},
        {{ clean_imgw_metric('cisnienie_morze', 'status_cisnienie_morze', 'pressure_sea_level_hpa') }},
        {{ clean_imgw_metric('opad_6h', 'status_opad_6h', 'total_precipitation_6h_mm', zero_on_no_phenomenon=true) }},
        trim(source_file) as source_file,
        ingested_at

    from source
),

cleaned as (
    select *
    from casted 
    where measured_at is not null
)

select *
from cleaned
{{ filter_dev_date_range() }}
qualify row_number() over(
    partition by station_id_long, measured_at
    order by ingested_at desc
) = 1
