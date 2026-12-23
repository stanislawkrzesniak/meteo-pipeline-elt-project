with gios_sensors as (
    select *
    from {{ ref('stg_gios_sensors') }}
)

select 
    sensor_code,
    indicator_code,
    indicator_name,
    averaging_time,
    measurement_type,
    closed_at = date '9999-12-31' as is_active,
    opened_at,
    closed_at
from gios_sensors