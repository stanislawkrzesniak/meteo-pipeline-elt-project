with stations as (
    select 
        station_code,
        old_station_codes,
        opened_at
    from {{ ref('stg_gios_stations') }}
),

mapped_codes as (
    -- 1. Unnest comma-separated legacy station codes
    select
        s.station_code as current_station_code,
        trim(old_code) as legacy_station_code,
        s.opened_at,
        false as is_self_mapping
    from stations as s
    cross join unnest(split(s.old_station_codes, ',')) as old_code
    where nullif(trim(old_code), '') is not null
      and trim(old_code) != s.station_code

    union all

    -- 2. Map every current station_code to itself
    select
        station_code as current_station_code,
        station_code as legacy_station_code,
        opened_at,
        true as is_self_mapping
    from stations
)

select
    legacy_station_code,
    current_station_code
from mapped_codes
qualify row_number() over (
    partition by legacy_station_code
    order by
        -- Priority 0: Exact match to an existing current station_code always wins
        is_self_mapping desc,
        -- Priority 1: Prefer fixed stations over mobile ones
        case when current_station_code like '%MOB' then 1 else 0 end asc,
        -- Priority 2: Closest string similarity (Levenshtein distance) for same street/location
        edit_distance(legacy_station_code, current_station_code) asc,
        -- Priority 3: Prefer the earlier opened station for historical continuity
        opened_at asc,
        -- Deterministic tie-breaker
        current_station_code asc
) = 1

