# Why Does SFO Run Late? US Flight Delays in 2024

An end-to-end batch data pipeline for the DataTalksClub Data Engineering
Zoomcamp final project. It loads a full year of US domestic flight records
into Google Cloud, models them in BigQuery with dbt, and presents the results
in Looker Studio, with a particular focus on departures from San Francisco
International Airport (SFO).

**Dashboard:** https://datastudio.google.com/reporting/b0818f0c-c5cc-43db-bf69-6a9746306cb6

## Problem description

SFO delays feel frequent and unpredictable, but anecdotes do not show whether
the airport is unusually delay-prone, which months are worst, or how carriers
compare. This project uses flight-level 2024 data to answer:

- How do daily SFO departure delays compare with the US overall?
- Which carriers have the highest share of departures delayed by at least
  15 minutes?
- Which months are worst for SFO departure delays and cancellations?

## Key findings

- The warehouse contains **7,079,061 flights** from 2024, including
  **134,978 SFO departures**.
- February had SFO's highest average `DepDelayMinutes`, at **22.9 minutes**;
  27.0% of SFO departures were delayed by at least 15 minutes.
- March had the highest SFO delayed-departure share, at **29.1%**.
- October was SFO's best month by average `DepDelayMinutes`, at
  **11.3 minutes**, with 16.1% delayed by at least 15 minutes.
- January was the cancellation outlier: **5.7%** of SFO departures were
  cancelled, compared with 0.3%-2.4% in every other month.

## Dataset

The source is the Bureau of Transportation Statistics (BTS) TranStats
**Reporting Carrier On-Time Performance (1987-present)** dataset. Each row is
a scheduled domestic flight operated by a reporting carrier.

This project uses the 12 monthly PREZIP files for 2024:

```text
https://transtats.bts.gov/PREZIP/On_Time_Reporting_Carrier_On_Time_Performance_1987_present_2024_<M>.zip
```

`<M>` is not zero-padded: January is `1`, not `01`. The downloaded CSVs have
110 columns, including flight date, carrier, origin and destination,
scheduled and actual times, departure and arrival delays, cancellations,
diversions, distance, and delay-cause minutes. The 12 extracted CSVs uploaded
to the data lake total about 3.0 GiB.

## Architecture

```text
BTS monthly ZIP files
        |
        v
Kestra monthly ingestion flow
(download with retries -> extract -> upload ZIP and CSV)
        |
        v
Google Cloud Storage data lake
(raw/ ZIP files, csv/ extracted CSV files)
        |
        v
BigQuery flights_raw
        |
        v
BigQuery flights_partitioned
(42 analysis columns, partitioned and clustered)
        |
        v
dbt staging view and three mart tables
        |
        v
Looker Studio dashboard
```

Terraform provisions the Google Cloud Storage bucket and BigQuery dataset.
The published 2024 warehouse was initially loaded from the 12 CSVs in GCS;
the Kestra flow codifies the monthly download, extraction, lake upload, and
month-table load for repeatable ingestion.

## Cloud infrastructure

Terraform in `terraform/` creates:

- a Google Cloud Storage bucket named `<project>-flight-lake`;
- a BigQuery dataset named `flight_delays`;
- both in `us-central1` by default.

The Google provider is constrained to `~> 6.0`. Credentials and Terraform
state are intentionally excluded from Git.

## Orchestration

`kestra/10_flight_delays_gcp.yaml` is a manual-run, multi-step Kestra flow.
It accepts a year and month, then:

1. labels the execution;
2. downloads the BTS ZIP with five curl retries and extracts the CSV;
3. uploads the ZIP to `raw/` in GCS;
4. uploads the CSV to `csv/` in GCS;
5. loads the month into a month-specific BigQuery table such as
   `flights_2024_1`;
6. purges the execution files.

There is deliberately no schedule trigger. This is a historical monthly
backfill, and manual execution avoids surprise cloud runs and costs. Running
the flow for months 1-12 places all 12 CSVs in the lake; the full-year raw
table can then be loaded from those CSVs as shown below.

### Kestra verification status

The flow was imported and saved in Kestra on December 10, 2026. Its first test
run stopped at `download_extract` because BTS TranStats repeatedly reset the
HTTPS connection; all five curl retries failed, and the same URL also failed
from outside Kestra. The URL and flow configuration were checked, but the
downstream Kestra upload and BigQuery tasks still need a successful rerun
when the source is reachable again. The warehouse, dbt models, tests, and
dashboard described here were built and verified from the previously loaded
2024 CSVs.

## Data warehouse

`warehouse/create_partitioned_table.sql` creates `flights_partitioned` from
`flights_raw`, retaining 42 columns needed for analysis and dropping the
detailed diversion fields and redundant codes. The untouched source files
remain in the data lake.

The table is:

```sql
PARTITION BY FlightDate
CLUSTER BY Reporting_Airline, Origin
```

Daily partitioning matches the project's date and month filters and lets
BigQuery prune irrelevant dates. Clustering by carrier and then origin
matches the two main analytical access patterns: carrier comparisons and
airport-focused queries such as SFO departures. The verified table has
7,079,061 rows across 366 flight dates.

## Transformations

dbt models live in `dbt/models/`:

| Model | Grain | Purpose |
| --- | --- | --- |
| `stg_flights` | One row per flight | Staging view over `flights_partitioned`, with boolean flags for SFO origin/destination, cancellation, diversion, and departure/arrival delays of at least 15 minutes |
| `mart_daily_flights` | One row per day | Daily US flight counts, average departure and arrival delay minutes, delayed and cancelled shares, SFO departures, and SFO average departure delay |
| `mart_carrier_monthly` | One row per month and carrier | Monthly carrier flight counts, delay averages, delayed and cancelled shares, and SFO departures |
| `mart_sfo_monthly` | One row per month | SFO departures, delay and cancellation measures, and total carrier, weather, NAS, late-aircraft, and security delay minutes |

The verified dbt run built four models: 366 daily rows, 180 carrier-month
rows, and 12 SFO-month rows, plus the staging view. All six dbt data tests
passed. The tests check uniqueness and non-null dates or months where those
fields define the mart grain, and non-null month and carrier fields in the
carrier mart.

## Dashboard

The Looker Studio dashboard contains three tiles:

1. **Temporal:** a daily time series from `mart_daily_flights` comparing US
   average `DepDelayMinutes` with SFO average `DepDelayMinutes`.
2. **Categorical:** a horizontal carrier bar chart from
   `mart_carrier_monthly`. Its calculated field is
   `pct_dep_delayed_15 * 100`, aggregated with `AVG` and displayed as a whole
   percent. This is therefore an unweighted average of a carrier's monthly
   delayed-departure percentages, not a flight-weighted annual percentage.
3. **SFO monthly:** a bar chart from `mart_sfo_monthly` showing average
   `DepDelayMinutes` by month.

## Repository layout

```text
.
|-- README.md
|-- terraform/
|   |-- main.tf
|   |-- variables.tf
|   `-- .terraform.lock.hcl
|-- kestra/
|   `-- 10_flight_delays_gcp.yaml
|-- warehouse/
|   `-- create_partitioned_table.sql
`-- dbt/
    |-- dbt_project.yml
    `-- models/
        |-- staging/
        |   |-- sources.yml
        |   `-- stg_flights.sql
        `-- marts/
            |-- mart_daily_flights.sql
            |-- mart_carrier_monthly.sql
            |-- mart_sfo_monthly.sql
            `-- marts.yml
```

Downloaded data, credentials, `dbt/profiles.yml`, dbt build output, and
Terraform state are not committed.

## Reproducing the project

### Prerequisites

- A Google Cloud project with Cloud Storage and BigQuery enabled
- A service-account key stored outside this repository
- Terraform
- Google Cloud CLI, including `bq`
- An existing Kestra installation with the GCP plugin
- Python with `dbt-core==1.10.15` and `dbt-bigquery==1.10.0`
- Looker Studio access

This repository contains the Kestra flow YAML, not a Kestra Docker Compose
stack.

Before running it in another Google Cloud project, replace the project ID
and bucket name in:

- `kestra/10_flight_delays_gcp.yaml`
- `warehouse/create_partitioned_table.sql`
- `dbt/models/staging/sources.yml`
- your local `dbt/profiles.yml`

### 1. Provision Google Cloud

```bash
export GOOGLE_APPLICATION_CREDENTIALS="/absolute/path/to/service-account.json"
cd terraform
terraform init
terraform plan -var="project=YOUR_PROJECT_ID"
terraform apply -var="project=YOUR_PROJECT_ID"
cd ..
```

Review the plan before applying it.

### 2. Configure and run Kestra

Configure a Kestra secret named `GCP_CREDS` containing the service-account
credentials. In the local Kestra OSS setup used for this project, the secret
is supplied as a base64-encoded `SECRET_GCP_CREDS` environment variable.

Import `kestra/10_flight_delays_gcp.yaml`, then execute it once for each
month from 1 through 12 with year `2024`. Confirm that 12 CSVs are present:

```bash
gcloud storage ls "gs://YOUR_PROJECT_ID-flight-lake/csv/flights_2024_*.csv"
```

### 3. Load the full-year raw table

```bash
bq load \
  --project_id=YOUR_PROJECT_ID \
  --replace \
  --source_format=CSV \
  --skip_leading_rows=1 \
  --autodetect \
  flight_delays.flights_raw \
  "gs://YOUR_PROJECT_ID-flight-lake/csv/flights_2024_*.csv"
```

### 4. Create the partitioned and clustered table

```bash
bq query \
  --project_id=YOUR_PROJECT_ID \
  --use_legacy_sql=false \
  < warehouse/create_partitioned_table.sql
```

Verify the result:

```bash
bq query \
  --project_id=YOUR_PROJECT_ID \
  --use_legacy_sql=false \
  "SELECT COUNT(*) AS total_rows, COUNT(DISTINCT FlightDate) AS days, COUNTIF(Origin = 'SFO') AS sfo_departures FROM flight_delays.flights_partitioned"
```

For the files used in the published dashboard, the expected result is
7,079,061 rows, 366 days, and 134,978 SFO departures. BTS can revise source
files, so a later download may produce slightly different counts.

### 5. Run dbt

Create a local `dbt/profiles.yml` like this:

```yaml
flight_delays:
  target: dev
  outputs:
    dev:
      type: bigquery
      method: service-account
      project: YOUR_PROJECT_ID
      dataset: flight_delays
      keyfile: /absolute/path/to/service-account.json
      location: us-central1
      threads: 4
```

Then run:

```bash
cd dbt
dbt debug --profiles-dir .
dbt run --profiles-dir .
dbt test --profiles-dir .
cd ..
```

### 6. Build the dashboard

In Looker Studio, add the three BigQuery mart tables as data sources and
create the daily time series, carrier bar chart, and SFO monthly bar chart
described in the Dashboard section.

## Limitations

- BTS covers reporting carriers and scheduled domestic flights; it is not a
  record of every flight in US airspace.
- The carrier dashboard tile averages monthly percentages without weighting
  by monthly flight volume.
- The Kestra flow still needs a successful end-to-end rerun after the
  December 10, 2026 BTS connection failures.
- Project and bucket names are explicit in the flow, warehouse SQL, and dbt
  source, so they must be changed when reproducing the project elsewhere.
