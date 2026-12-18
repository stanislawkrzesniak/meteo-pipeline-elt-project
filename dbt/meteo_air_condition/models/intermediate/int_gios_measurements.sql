{{
    config(
        materialized='incremental',
        unique_key='measurement_id',
        incremental_strategy='merge',
        incremental_predicates=[
            "DBT_INTERNAL_DEST.measured_at >= timestamp_sub(current_timestamp(), interval {{ var('lookback_days') }} day)"
        ],
        partition_by={
            "field": "measured_at",
            "data_type": "timestamp",
            "granularity": "month"
        },
        cluster_by=[
            'sensor_code',
            'measured_at'
        ]
    )
}}

{% if not is_incremental() %}
with historical_gios_measurements as (
    select 
        sensors.sensor_code,
        measurements.measurement_value,
        measurements.measured_at,
        measurements.ingested_at,
        -- Historical archive records take priority over live API records
        1 as priority 
    from {{ ref('stg_gios_air_historical') }} as measurements
    inner join {{ ref('int_gios_station_code_map') }} as stations
        on  measurements.station_code = stations.legacy_station_code
    inner join {{ ref('stg_gios_sensors')}} as sensors
        on stations.current_station_code = sensors.station_code
            and measurements.indicator_code = sensors.indicator_code,
            and measurements.averaging_time = sensors.averaging_time,
    {% if is_incremental() %} 
        where measured_at >= timestamp_sub(current_timestamp(), interval 3 day) 
    {% endif %}
),
{% endif %}

api_gios_measurements as (
    select 
        sensor_code,
        measurement_value,
        measured_at,
        ingested_at,
        2 as priority 
    from {{ ref('stg_gios_air_api') }}
    {% if is_incremental() %} 
        where ingested_at >= timestamp_sub(current_timestamp(), interval {{ var('lookback_days') }} day) 
    {% endif %}    
),


unioned as (
    select * from api_gios_measurements

    {% if not is_incremental() %}
    union all
    select * from historical_gios_measurements
    {% endif %}
),

deduplicated as (
    select 
        {{ dbt_utils.generate_surrogate_key(['sensor_code', 'measured_at'])}} as measurement_id,
        sensor_code,
        measurement_value,
        measured_at,
        ingested_at
    from unioned 
    qualify row_number() over(
        partition by sensor_code, measured_at
        order by priority asc, igested_at desc
    ) = 1
)

select *
from deduplicated
