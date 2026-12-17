-- =====================================================================
-- 00_setup.sql  |  Run once in the Databricks SQL editor (serverless)
-- Creates the catalog, the layered schemas and a landing volume.
-- =====================================================================
-- Layering (ELT):
--   raw           : files loaded exactly as delivered (all STRING / VARIANT)
--   staging       : dbt - renamed, typed, standardised, DQ flags added (views)
--   intermediate  : dbt - business logic: classification, spatial join (tables)
--   marts         : dbt - star schema consumed by Power BI (tables)
-- dbt creates staging / intermediate / marts itself; we only create raw here.
--
-- If CREATE CATALOG is not allowed in your Free Edition workspace, use the
-- default `workspace` catalog instead: replace ev_nz with workspace below and
-- set `catalog: workspace` in the dbt connection.
-- =====================================================================

CREATE CATALOG IF NOT EXISTS ev_nz
  COMMENT 'FIRN case study: NZ EV registrations vs public charging';

USE CATALOG ev_nz;

CREATE SCHEMA IF NOT EXISTS raw
  COMMENT 'Source files loaded as-is. No cleaning. Append-only, with load metadata.';

CREATE VOLUME IF NOT EXISTS raw.landing
  COMMENT 'Upload source files here (Catalog Explorer > raw > landing > Upload).';

-- After running this, upload into /Volumes/ev_nz/raw/landing/ :
--   Motor_Vehicle_Register.csv
--   EV_Roam_charging_stations.json
--   statsnz_ta_boundaries.csv      (Stats NZ Datafinder, Territorial Authority 2025
--                                   generalised, export as CSV with WKT, CRS WGS84 / EPSG:4326)
--   statsnz_ta_population.csv      (Stats NZ subnational population estimates by TA)

-- Quick check that spatial SQL works on this warehouse (should return true):
SELECT st_contains(
         st_geomfromtext('POLYGON((0 0,10 0,0 10,0 0))'),
         st_geomfromtext('POINT(1 1)')) AS spatial_sql_ok;
