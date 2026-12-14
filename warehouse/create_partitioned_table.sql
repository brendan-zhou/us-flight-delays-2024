CREATE OR REPLACE TABLE `de-zoomcamp-brendan-26.flight_delays.flights_partitioned`
PARTITION BY FlightDate
CLUSTER BY Reporting_Airline, Origin
AS
SELECT
  FlightDate, Year, Quarter, Month, DayofMonth, DayOfWeek,
  Reporting_Airline, DOT_ID_Reporting_Airline, IATA_CODE_Reporting_Airline,
  Flight_Number_Reporting_Airline,
  OriginAirportID, Origin, OriginCityName, OriginState,
  DestAirportID, Dest, DestCityName, DestState,
  CRSDepTime, DepTime, DepDelay, DepDelayMinutes, DepDel15, DepTimeBlk, TaxiOut,
  CRSArrTime, ArrTime, ArrDelay, ArrDelayMinutes, ArrDel15,
  Cancelled, CancellationCode, Diverted,
  CRSElapsedTime, ActualElapsedTime, AirTime, Distance,
  CarrierDelay, WeatherDelay, NASDelay, SecurityDelay, LateAircraftDelay
FROM `de-zoomcamp-brendan-26.flight_delays.flights_raw`;
