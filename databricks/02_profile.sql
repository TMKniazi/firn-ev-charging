-- =====================================================================
-- 02_profile.sql  |  Profile raw data BEFORE modelling.
-- Every finding goes into docs/data_quality_log.md with its row count.
-- Run block by block in the SQL editor.
-- =====================================================================
USE CATALOG ev_nz;

-- =========================== VEHICLE REGISTER ========================
-- P1. Columns actually present (confirm names used in stg_mvr__vehicles)
DESCRIBE TABLE raw.mvr_vehicles;

-- P2. Malformed rows
SELECT count(*) AS rescued_rows FROM raw.mvr_vehicles WHERE _rescued_data IS NOT NULL;

-- P3. Motive power values (spelling / case variants, unexpected types)
SELECT MOTIVE_POWER, count(*) n FROM raw.mvr_vehicles GROUP BY 1 ORDER BY n DESC;

-- P4. Vehicle types (motorbikes, trailers, buses etc.)
SELECT VEHICLE_TYPE, count(*) n FROM raw.mvr_vehicles GROUP BY 1 ORDER BY n DESC;

-- P5. First registration year/month validity (expected 2015 .. May 2026)
SELECT FIRST_NZ_REGISTRATION_YEAR y, count(*) n
FROM raw.mvr_vehicles GROUP BY 1 ORDER BY 1;

SELECT count(*) AS bad_month
FROM raw.mvr_vehicles
WHERE try_cast(FIRST_NZ_REGISTRATION_MONTH AS INT) NOT BETWEEN 1 AND 12
   OR FIRST_NZ_REGISTRATION_MONTH IS NULL;

SELECT count(*) AS after_snapshot   -- registrations after 31 May 2026
FROM raw.mvr_vehicles
WHERE try_cast(FIRST_NZ_REGISTRATION_YEAR AS INT) > 2026
   OR (try_cast(FIRST_NZ_REGISTRATION_YEAR AS INT) = 2026
       AND try_cast(FIRST_NZ_REGISTRATION_MONTH AS INT) > 5);

-- P6. Location: TLA values (nulls, casing, spelling variants)
SELECT TLA, count(*) n FROM raw.mvr_vehicles GROUP BY 1 ORDER BY 1;

-- P7. Duplicates: exact duplicate rows, and duplicate vehicle identifiers
SELECT count(*) - count(DISTINCT hash(*)) AS exact_dup_rows
FROM (SELECT * EXCEPT (_source_file, _loaded_at, _rescued_data) FROM raw.mvr_vehicles);

SELECT count(*) AS rows, count(DISTINCT OBJECTID) AS distinct_objectid
FROM raw.mvr_vehicles;

SELECT VIN11, CHASSIS7, MAKE, MODEL, count(*) n
FROM raw.mvr_vehicles
WHERE VIN11 IS NOT NULL
GROUP BY ALL HAVING count(*) > 1 ORDER BY n DESC LIMIT 50;

-- P8. Null rate of key columns
SELECT
  count(*)                                           AS total,
  count_if(MOTIVE_POWER IS NULL)                     AS null_motive_power,
  count_if(VEHICLE_TYPE IS NULL)                     AS null_vehicle_type,
  count_if(TLA IS NULL OR trim(TLA) = '')            AS null_tla,
  count_if(FIRST_NZ_REGISTRATION_YEAR IS NULL)       AS null_reg_year,
  count_if(MAKE IS NULL)                             AS null_make
FROM raw.mvr_vehicles;

-- P9. Makes / models that look wrong for an EV file (e.g. petrol-only models)
SELECT MAKE, MOTIVE_POWER, count(*) n FROM raw.mvr_vehicles
GROUP BY ALL ORDER BY n DESC LIMIT 100;

-- =========================== EV ROAM ================================
-- S1. Structure of one record (confirm field names for stg_evroam__stations)
SELECT schema_of_variant(record) FROM raw.evroam_stations LIMIT 1;
SELECT record FROM raw.evroam_stations LIMIT 5;

-- S2. Field-level schema across ALL records (catches inconsistent types)
SELECT schema_of_variant_agg(record) FROM raw.evroam_stations;

-- After confirming field names, run the remaining checks on the staging view:
-- S3. Coordinates outside NZ / swapped lat-lon
SELECT
  count_if(NOT is_valid_location)  AS invalid_location,
  count_if(is_latlon_swapped)      AS swapped,
  count_if(latitude IS NULL)       AS null_coords
FROM ev_nz.staging.stg_evroam__stations;

-- S4. Duplicates (same name + location)
SELECT station_name, round(latitude,4), round(longitude,4), count(*) n
FROM ev_nz.staging.stg_evroam__stations
GROUP BY ALL HAVING count(*) > 1;

-- S5. Connector power and counts
SELECT current_type, min(power_kw), max(power_kw), count(*) n,
       count_if(power_kw <= 0 OR power_kw IS NULL) AS bad_kw
FROM ev_nz.staging.stg_evroam__connectors GROUP BY 1;

-- S6. Operational dates (needed for the 'stations over time' trend)
SELECT year(date_first_operational) y, count(*) n
FROM ev_nz.staging.stg_evroam__stations GROUP BY 1 ORDER BY 1;

-- S7. Operator name variants
SELECT operator_raw, count(*) n FROM ev_nz.staging.stg_evroam__stations
GROUP BY 1 ORDER BY 1;
