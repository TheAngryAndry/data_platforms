BEGIN;

DROP EXTERNAL TABLE IF EXISTS :"team".:"ext";
CREATE READABLE EXTERNAL TABLE :"team".:"ext" (
    pickup_day      date,
    pickup_zone_id  integer,
    passenger_count numeric,
    trip_distance   numeric,
    amount_cents    integer,
    vendor_id       smallint,
    pickup_at       timestamp without time zone,
    dropoff_at      timestamp without time zone
)
LOCATION (:'csv_url')
FORMAT 'CSV' (HEADER);

SELECT count(*) AS external_rows, count(*) = :'source_rows'::bigint AS external_ok
FROM :"team".:"ext"
\gset
\echo External table rows: :external_rows
\if :external_ok
\else
DO $$ BEGIN RAISE EXCEPTION 'External table row count differs from the CSV'; END $$;
\endif

DROP TABLE IF EXISTS :"team".:"daily";
DROP TABLE IF EXISTS :"team".:"taxi";
CREATE TABLE :"team".:"taxi" (LIKE :"team".:"ext")
USING heap
DISTRIBUTED BY (pickup_at);

INSERT INTO :"team".:"taxi"
SELECT * FROM :"team".:"ext";

SELECT count(*) AS taxi_rows,
       count(*) = :'source_rows'::bigint AS taxi_ok,
       count(DISTINCT pickup_at) AS pickup_timestamps
FROM :"team".:"taxi"
\gset
\echo Internal table rows: :taxi_rows
\echo Distinct pickup timestamps: :pickup_timestamps
\if :taxi_ok
\else
DO $$ BEGIN RAISE EXCEPTION 'Internal table row count differs from the CSV'; END $$;
\endif

\echo Trip distribution by primary segment
SELECT gp_segment_id, count(*) AS trip_count
FROM :"team".:"taxi"
GROUP BY gp_segment_id
ORDER BY gp_segment_id;

WITH segment_counts AS (
    SELECT gp_segment_id AS segment_id, count(*) AS trip_count
    FROM :"team".:"taxi"
    GROUP BY gp_segment_id
)
SELECT coalesce(array_agg(segment_id ORDER BY segment_id) = ARRAY[0, 1]
                AND max(trip_count) <= 2 * min(trip_count), false) AS distribution_ok,
       round(max(trip_count)::numeric / nullif(min(trip_count), 0), 4) AS skew_ratio
FROM segment_counts
\gset
\echo Segment skew (max/min): :skew_ratio
\if :distribution_ok
\else
DO $$ BEGIN RAISE EXCEPTION 'Expected segments 0 and 1 and at most 2x skew'; END $$;
\endif

\echo Five busiest pickup hours (local time)
SELECT extract(hour FROM pickup_at)::integer AS pickup_hour,
       count(*) AS trip_count,
       round(sum(amount_cents) / 100.0, 2) AS revenue_usd
FROM :"team".:"taxi"
GROUP BY 1
ORDER BY trip_count DESC, pickup_hour
LIMIT 5;

\echo Five busiest pickup zones
SELECT t.pickup_zone_id, coalesce(z.borough, 'Unknown') AS borough,
       coalesce(z.zone, 'Unknown') AS zone,
       count(*) AS trip_count,
       round(sum(t.amount_cents) / 100.0, 2) AS revenue_usd
FROM :"team".:"taxi" AS t
LEFT JOIN public.taxi_zones AS z ON z.location_id = t.pickup_zone_id
GROUP BY 1, 2, 3
ORDER BY trip_count DESC, pickup_zone_id, borough, zone
LIMIT 5;

CREATE TABLE :"team".:"daily" USING heap AS
SELECT pickup_day,
       count(*) AS trip_count,
       round(sum(amount_cents) / 100.0, 2) AS revenue_usd,
       round(avg(trip_distance), 3) AS avg_distance_miles
FROM :"team".:"taxi"
GROUP BY pickup_day
DISTRIBUTED BY (pickup_day);

\echo Daily summary
SELECT pickup_day, trip_count, revenue_usd, avg_distance_miles
FROM :"team".:"daily"
ORDER BY pickup_day;

SELECT count(*) AS day_count, sum(trip_count) AS daily_trips, sum(revenue_usd) AS daily_revenue,
       sum(trip_count) = :'source_rows'::bigint
       AND sum(revenue_usd) IS NOT DISTINCT FROM (
           SELECT sum(amount_cents) / 100.0 FROM :"team".:"taxi"
       ) AS daily_ok
FROM :"team".:"daily"
\gset
\echo Daily summary totals (days, trips, USD): :day_count :daily_trips :daily_revenue
\if :daily_ok
\else
DO $$ BEGIN RAISE EXCEPTION 'Daily summary totals differ from the loaded trips'; END $$;
\endif

ANALYZE :"team".:"taxi";
ANALYZE :"team".:"daily";
DROP EXTERNAL TABLE :"team".:"ext";
COMMIT;

\echo Relation sizes in bytes
WITH sizes AS (
    SELECT pg_total_relation_size(format('%I.%I', :'team', :'taxi')::regclass) AS taxi_bytes,
           pg_total_relation_size(format('%I.%I', :'team', :'daily')::regclass) AS daily_bytes
)
SELECT taxi_bytes, daily_bytes, taxi_bytes + daily_bytes AS total_bytes
FROM sizes;

SELECT to_regclass(format('%I.%I', :'team', :'ext')) IS NULL AS external_table_removed;
