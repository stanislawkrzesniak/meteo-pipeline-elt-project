with source as(
    select * from {{ source('gios', 'air_quality_gios')}}
),

deduplicated as (
    select 
        *,
        row_number() over(
            partition by sensor_id, `Kod stanowiska`, `Data`
            order by ingested_at desc
        ) as rn
    from source
    where sensor_id is not null
        and `Kod stanowiska` is not null
        and `Data` is not null
),

cleaned as (
    select 
        trim(sensor_id) as sensor_id,
        trim(`Kod stanowiska`) as measurement_code,
        safe_cast(trim(`Wartość`) as numeric) as measurement_value,
        timestamp_trunc(
            safe.parse_timestamp(
                '%Y-%m-%d %H:%M:%E*S',
                trim(`Data`),
                'Europe/Warsaw'
            ),
            hour
        ) as measured_at,
        ingested_at
    from deduplicated
    where rn = 1
)

select 
    concat(measurement_code, '_', format_timestamp('%Y%m%d%H', measured_at)) as measurement_id,
    *
from cleaned

{{ filter_dev_date_range() }}
