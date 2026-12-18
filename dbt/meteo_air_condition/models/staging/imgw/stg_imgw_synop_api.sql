with source as (
    select * from {{ source('imgw', 'imgw_synop') }}
    where id_stacji is not null
        and data_pomiaru is not null
        and godzina_pomiaru is not null
),

cleaned as (
    select 
        trim(id_stacji) as api_station_id,
        initcap(trim(stacja)) as station_name,
        safe.parse_timestamp(
            '%Y-%m-%d %H:%M:%S',
            concat(
                trim(data_pomiaru), ' ',
                lpad(coalesce(nullif(trim(godzina_pomiaru), ''), '0'), 2, '0'),
                ':00:00'
            ),
            'UTC'
        ) as measured_at,
        safe_cast(trim(replace(temperatura, ',', '.')) as numeric) as temperature_c,	
        safe_cast(trim(replace(predkosc_wiatru, ',', '.')) as numeric) as wind_speed_ms,
        safe_cast(kierunek_wiatru as integer) as wind_direction_deg,
        safe_cast(trim(replace(wilgotnosc_wzgledna, ',', '.')) as numeric) as relative_humidity_pct,
        safe_cast(trim(replace(suma_opadu, ',', '.')) as numeric) as precipitation_24h_mm, 
        safe_cast(trim(replace(cisnienie, ',', '.')) as numeric) as pressure_sea_level_hpa,
        ingested_at

    from source
),

final as (
    select 
        api_station_id,
        case
            when length(api_station_id) = 5 
                and left(api_station_id, 2) = '12'  
               then substring(api_station_id, 3)
            when length(api_station_id) = 3 
                then api_station_id
            else api_station_id
        end as station_id,
        station_name,
        measured_at,
        temperature_c,	
        wind_speed_ms,
        wind_direction_deg,
        relative_humidity_pct,
        precipitation_24h_mm, 
        pressure_sea_level_hpa,
        ingested_at
    from 
        cleaned
    where measured_at is not null
)

select 
    *
from final
{{ filter_dev_date_range() }}
qualify row_number() over(
    partition by station_id, measured_at
    order by ingested_at desc
) = 1
