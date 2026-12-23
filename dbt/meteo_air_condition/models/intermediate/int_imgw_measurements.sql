{{
    config(
        materialized='incremental',
        unique_key='measurement_id',
        incremental_strategy='merge',
        incremental_predicates=[
            "DBT_INTERNAL_DEST.measured_at >= timestamp_sub(current_timestamp(), interval " ~ var('lookback_days') ~ " day)"
        ],
        partition_by={
            "field": "measured_at",
            "data_type": "timestamp",
            "granularity": "month"
        },
        cluster_by=[
            'station_id_long',
            'measured_at'
        ]
    )
}}

with api_imgw_measurements as(
    select 
        stations.station_id_long, 
        synop.station_name,
        cast(null as INT64) as cloudiness,
        synop.wind_direction_deg,
        synop.wind_speed_ms,
        synop.temperature_c,
        synop.relative_humidity_pct,
        synop.pressure_sea_level_hpa,
        cast(null as numeric) total_precipitation_6h_mm,
        synop.precipitation_24h_mm,
        synop.measured_at,
        synop.ingested_at,
        2 as priority
    from {{ ref('stg_imgw_synop_api') }} as synop
    -- Map short API station_id to 9-digit station_id_long using SCD Type 2 validity dates
    inner join {{ ref('stg_imgw_stations_scd') }} as stations
        on synop.station_id = stations.station_id
        and date(synop.measured_at) between stations.valid_from and stations.valid_to
    {% if is_incremental() %} 
        where synop.ingested_at >= timestamp_sub(current_timestamp(), interval {{ var('lookback_days') }} day) 
    {% endif %}    
),

{% if not is_incremental() %}
historical_imgw_measurements as(
    select 
        station_id_long,
        station_name,
        cloudiness,
        wind_direction_deg,
        wind_speed_ms,
        temperature_c,
        relative_humidity_pct,
        pressure_sea_level_hpa,
        total_precipitation_6h_mm,
        -- Aggregate 6h precipitation reports (12:00, 18:00, 00:00, 06:00) into a 24h sum at 06:00 UTC.
        -- Shifting by +15h aligns all four timestamps into the same calendar day partition.
        case
            when extract(hour from measured_at) = 6
                 and count(total_precipitation_6h_mm) over (
                     partition by
                         station_id_long,
                         timestamp_trunc(timestamp_add(measured_at, interval 15 hour), day)
                 ) = 4
            then sum(total_precipitation_6h_mm) over (
                     partition by
                         station_id_long,
                         timestamp_trunc(timestamp_add(measured_at, interval 15 hour), day)
                 )
        end as precipitation_24h_mm,
        measured_at,
        ingested_at,
        -- Historical archive records take priority over live API records
        1 as priority
    from {{ ref('stg_imgw_synop_historical') }}
),
{% endif %}

unioned as(
    select * from api_imgw_measurements

    {% if not is_incremental() %}
    union all
    select * from historical_imgw_measurements
    {% endif %}
),

deduplicated as (
    select 
        *
    from unioned
    qualify row_number() over (
        partition by station_id_long, measured_at
        order by priority asc
    ) = 1
)

select 
    {{ dbt_utils.generate_surrogate_key(['station_id_long', 'measured_at'])}} as measurement_id,
    station_id_long,
    station_name,
    cloudiness,
    wind_direction_deg,
    wind_speed_ms,
    temperature_c,
    relative_humidity_pct,
    pressure_sea_level_hpa,
    total_precipitation_6h_mm,
    -- Forward-fill the 06:00 UTC 24h precipitation sum across 06:00 D -> 05:00 D+1
    -- to match the native behavior of the IMGW API feed
    coalesce(
        precipitation_24h_mm,
        max(precipitation_24h_mm) over (
            partition by
                station_id_long,
                timestamp_trunc(timestamp_sub(measured_at, interval 6 hour), day)
        )
    ) as precipitation_24h_mm,
    measured_at,
    ingested_at
from deduplicated
