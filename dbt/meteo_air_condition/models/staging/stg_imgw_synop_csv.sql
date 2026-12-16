with source as (
    select * from {{ source('imgw', 'imgw_synop_csv')}}
),

deduplicated as (
    select 
        *,
        row_number() over(
            partition by kod_stacji, rok, miesiac, dzien, godzina
            order by ingested_at desc
        ) as rn
    from source
    where kod_stacji is not null
      and rok is not null
      and miesiac is not null
      and dzien is not null
      and godzina is not null
),

cleaned as (
    select
        trim(kod_stacji) as csv_station_code,
        upper(trim(nazwa_stacji)) as station_name,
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
        {{ clean_imgw_metric('opad_6h', 'status_opad_6h', 'total_precipitation_6h_mm', 'numeric', zero_on_no_phenomenon=true) }},
        trim(source_file) as source_file,
        ingested_at

    from deduplicated
    where rn = 1
)

select 
    concat(station_name, '_', format_timestamp('%Y%m%d%H', measured_at)) as measurement_id,
    *
from cleaned

-- Sample records for dev environment using date filter
{% if target.name == 'dev' %}
where measured_at >= timestamp("{{ var('dev_start_date') }}") 
    and measured_at < timestamp("{{ var('dev_end_date') }}")
{% endif %}