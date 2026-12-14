{{ config(materialized='table') }}

select
    Month,
    Reporting_Airline,
    count(*) as flights,
    avg(DepDelayMinutes) as avg_dep_delay_minutes,
    avg(ArrDelayMinutes) as avg_arr_delay_minutes,
    countif(is_dep_delayed_15) / count(*) as pct_dep_delayed_15,
    countif(is_cancelled) / count(*) as pct_cancelled,
    countif(is_sfo_origin) as sfo_departures
from {{ ref('stg_flights') }}
group by 1, 2
