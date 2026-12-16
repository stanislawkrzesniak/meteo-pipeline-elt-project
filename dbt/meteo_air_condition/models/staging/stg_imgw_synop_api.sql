with source as (
    select * from {{ source('imgw', 'imgw_synop') }}
),

deduplicated as (
    select 
        *,
        row_number() over(
            partition by id_stacji, data_pomiaru, godzina_pomiaru
            order by ingested_at desc
        ) as rn
    from source
    where id_stacji is not null
        and data_pomiaru is not null
        and godzina_pomiaru is not null
),

cleaned as (
    select 
        trim(id_stacji) as api_station_id,
        upper(trim(stacja)) as station_name,
        safe.parse_timestamp(
            '%Y-%m-%d %H:%M:%S',
            concat(
                trim(data_pomiaru), ' ',
                lpad(coalesce(nullif(trim(godzina_pomiaru), ''), '0'), 2, '0'),
                ':00:00'
            ),
            'UTC'
        ) as measured_at,
        safe_cast(temperatura as numeric) as temperature_c,	
        safe_cast(predkosc_wiatru as numeric) as wind_speed_ms,
        safe_cast(kierunek_wiatru as integer) as wind_direction_deg,
        safe_cast(wilgotnosc_wzgledna as numeric) as relative_humidity_pct,
        safe_cast(suma_opadu as numeric) as total_precipitation_mm, 
        safe_cast(cisnienie as numeric) as pressure_hpa,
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