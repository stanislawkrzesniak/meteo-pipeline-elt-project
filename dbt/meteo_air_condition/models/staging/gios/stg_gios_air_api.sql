with source as (
    select * 
    from {{ source('gios', 'air_quality_gios') }}
    where sensor_id is not null
      and `Kod stanowiska` is not null
      and `Data` is not null
),

casted as (
    select 
        trim(cast(sensor_id as string)) as sensor_id,
        trim(`Kod stanowiska`) as sensor_code,
        safe_cast(replace(trim(`Wartość`), ',', '.') as numeric) as measurement_value,
        timestamp_trunc(
            safe.parse_timestamp(
                '%Y-%m-%d %H:%M:%E*S',
                trim(`Data`),
                'Europe/Warsaw'
            ),
            hour
        ) as measured_at,
        ingested_at
    from source
),

cleaned as (
    select *
    from casted 
    where measured_at is not null
)

select 
    concat(sensor_code, '_', format_timestamp('%Y%m%d%H', measured_at)) as measurement_id,
    *
from cleaned
{{ filter_dev_date_range() }}
qualify row_number() over(
    partition by sensor_code, measured_at
    order by ingested_at desc
) = 1
