{{ config(materialized='table') }}

select
    Month,
    count(*) as sfo_departures,
    avg(DepDelayMinutes) as avg_dep_delay_minutes,
    countif(is_dep_delayed_15) / count(*) as pct_dep_delayed_15,
    countif(is_cancelled) / count(*) as pct_cancelled,
    sum(CarrierDelay) as total_carrier_delay_minutes,
    sum(WeatherDelay) as total_weather_delay_minutes,
    sum(NASDelay) as total_nas_delay_minutes,
    sum(LateAircraftDelay) as total_late_aircraft_delay_minutes,
    sum(SecurityDelay) as total_security_delay_minutes
from {{ ref('stg_flights') }}
where is_sfo_origin
group by 1
