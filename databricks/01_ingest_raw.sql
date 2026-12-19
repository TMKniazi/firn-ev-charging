-- =====================================================================
-- 01_ingest_raw.sql  |  Load landing files into raw tables, unchanged.
-- Principles:
--   * Everything lands as STRING (CSV) or VARIANT (JSON): no type inference,
--     so bad values are kept and can be measured, not silently nulled.
--   * Malformed CSV rows go to _rescued_data instead of being dropped.
--   * Every row carries _source_file and _loaded_at for lineage.
--   * CREATE OR REPLACE = full reload. Fine for one-off snapshots; on a real
--     project this would be COPY INTO / Auto Loader (incremental).
--   * Column mapping ('name' mode) on every CSV table: source headers are kept
--     exactly as delivered, even with spaces or brackets (the Stats NZ file has
--     'Year at 30 June'), instead of the load failing or columns being renamed.
-- =====================================================================
USE CATALOG ev_nz;

-- ---------------------------------------------------------------------
-- 1. Motor Vehicle Register (CSV)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE raw.mvr_vehicles
TBLPROPERTIES ('delta.columnMapping.mode' = 'name')
COMMENT 'NZTA Motor Vehicle Register snapshot 31 May 2026 (EV + hybrid only). Raw, all strings.'
AS
SELECT
  *,
  _metadata.file_name          AS _source_file,
  current_timestamp()          AS _loaded_at
FROM read_files(
  '/Volumes/ev_nz/raw/landing/Motor_Vehicle_Register.csv',
  format            => 'csv',
  header            => true,
  inferColumnTypes  => false,      -- keep every column as STRING
  multiLine         => true,       -- tolerate quoted line breaks
  rescuedDataColumn => '_rescued_data'
);

-- ---------------------------------------------------------------------
-- 2. EV Roam charging stations (JSON)
-- Read the whole file as text, parse to VARIANT, explode one row per station.
-- Works for a GeoJSON FeatureCollection ({"features":[...]}) or a plain array.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE raw.evroam_stations
COMMENT 'NZTA EV Roam charging stations snapshot 31 May 2026. One row per JSON record, kept as VARIANT.'
AS
WITH doc AS (
  SELECT parse_json(value) AS v, _metadata.file_name AS _source_file
  FROM read_files(
    '/Volumes/ev_nz/raw/landing/EV_Roam_charging_stations.json',
    format    => 'text',
    wholeText => true
  )
),
records AS (
  SELECT e.pos AS record_index, e.value AS record, d._source_file
  FROM doc d,
  LATERAL variant_explode(
    CASE WHEN schema_of_variant(d.v) LIKE 'ARRAY%' THEN d.v
         ELSE d.v:features END
  ) AS e
)
SELECT
  record_index,
  record,                 -- full original record (VARIANT)
  _source_file,
  current_timestamp() AS _loaded_at
FROM records;

-- ---------------------------------------------------------------------
-- 3. Stats NZ Territorial Authority boundaries (CSV with WKT geometry)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE raw.statsnz_ta_boundaries
TBLPROPERTIES ('delta.columnMapping.mode' = 'name')
COMMENT 'Stats NZ Territorial Authority 2025 generalised boundaries, WKT in EPSG:4326.'
AS
SELECT *, _metadata.file_name AS _source_file, current_timestamp() AS _loaded_at
FROM read_files(
  '/Volumes/ev_nz/raw/landing/statsnz_ta_boundaries.csv',
  format => 'csv', header => true, inferColumnTypes => false, multiLine => true
);

-- ---------------------------------------------------------------------
-- 4. Stats NZ population estimates by TA (CSV)  -- optional, but provided.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE raw.statsnz_ta_population
TBLPROPERTIES ('delta.columnMapping.mode' = 'name')
COMMENT 'Stats NZ subnational population estimates by Territorial Authority.'
AS
SELECT *, _metadata.file_name AS _source_file, current_timestamp() AS _loaded_at
FROM read_files(
  '/Volumes/ev_nz/raw/landing/statsnz_ta_population.csv',
  format => 'csv', header => true, inferColumnTypes => false
);

-- Row counts for the data-quality log (record these!)
SELECT 'mvr_vehicles' t, count(*) n FROM raw.mvr_vehicles
UNION ALL SELECT 'evroam_stations', count(*) FROM raw.evroam_stations
UNION ALL SELECT 'statsnz_ta_boundaries', count(*) FROM raw.statsnz_ta_boundaries
UNION ALL SELECT 'statsnz_ta_population', count(*) FROM raw.statsnz_ta_population;
