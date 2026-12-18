with historical_gios_measurements as (
    select 
        *,
        1 as priority 
    from {{ ref('stg_gios_air_historical') }}  
),

api_gios_measurements as (
    select 
        *,
        2 as priority 
    from {{ ref('stg_gios_air_api') }}    
),

-- TO DO
