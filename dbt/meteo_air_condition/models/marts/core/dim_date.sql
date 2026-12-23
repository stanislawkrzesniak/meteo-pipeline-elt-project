{{
    config(
        materialized='table'
    )
}}

with date_spine as (
    select
        date_day
    from
        unnest(generate_date_array('1950-01-01', '2030-12-31', interval 1 day)) as date_day
)

select
    -- 1. Primary Key
    cast(format_date('%Y%m%d', date_day) as int64) as date_key,

    -- 2. Base Date
    date_day,
    date_sub(date_day, interval 1 day) as prior_date_day,
    date_add(date_day, interval 1 day) as next_date_day,

    -- 3. Calendar Hierarchy 
    -- Year
    extract(year from date_day) as year_number,
    date_trunc(date_day, year) as year_start_date,
    last_day(date_day, year) as year_end_date,

    -- Month
    extract(month from date_day) as month_of_year,
    format_date('%B', date_day) as month_name, 
    format_date('%Y-%m', date_day) as year_month,
    date_trunc(date_day, month) as month_start_date,
    last_day(date_day, month) as month_end_date,

    -- Week (ISO - Monday as first day of the week)
    extract(isoweek from date_day) as iso_week_of_year,
    date_trunc(date_day, isoweek) as week_start_date,
    last_day(date_day, isoweek) as week_end_date,

    -- Day
    extract(dayofyear from date_day) as day_of_year,
    extract(day from date_day) as day_of_month,
    -- BigQuery: 1=Sunday, 2=Monday ... 7=Saturday -> to ISO (1=Mon, 7=Sun)
    mod(extract(dayofweek from date_day) + 5, 7) + 1 as day_of_week_iso,
    format_date('%A', date_day) as day_name,
    
    -- Seasons
    -- numbers for sorting purposes
    case
        when extract(month from date_day) in (12, 1, 2) then 1
        when extract(month from date_day) in (3, 4, 5) then 2
        when extract(month from date_day) in (6, 7, 8) then 3
        when extract(month from date_day) in (9, 10, 11) then 4
    end as meteorological_season_number,

    case
        when extract(month from date_day) in (12, 1, 2) then 'Winter'
        when extract(month from date_day) in (3, 4, 5) then 'Spring'
        when extract(month from date_day) in (6, 7, 8) then 'Summer'
        when extract(month from date_day) in (9, 10, 11) then 'Autumn'
    end as meteorological_season,

    case
        when format_date('%m-%d', date_day) between '03-21' and '06-21' then 'Spring'
        when format_date('%m-%d', date_day) between '06-22' and '09-22' then 'Summer'
        when format_date('%m-%d', date_day) between '09-23' and '12-21' then 'Autumn'
        else 'Winter'
    end as astronomical_season,
    -- 4. Flags
    extract(dayofweek from date_day) in (1, 7) as is_weekend,
    extract(dayofweek from date_day) not in (1, 7) as is_weekday,
    date_day = current_date('Europe/Warsaw') as is_current_day,
    date_trunc(date_day, month) = date_trunc(current_date('Europe/Warsaw'), month) as is_current_month,
    extract(year from date_day) = extract(year from current_date('Europe/Warsaw')) as is_current_year,
    
    -- Heating season in Poland (october - march)
    extract(month from date_day) in (10, 11, 12, 1, 2, 3) as is_heating_season,
    
    -- 5. Metadata
    current_timestamp() as _dbt_updated_at

from date_spine
