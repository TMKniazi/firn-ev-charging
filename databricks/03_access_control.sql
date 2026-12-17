-- =====================================================================
-- 03_access_control.sql  |  Unity Catalog access model (DESIGN)
-- Free Edition is a single-user workspace, so this documents the
-- production model rather than being run here. Groups/service principals
-- are created at account level by an admin; this script only grants.
--
-- Principles:
--   * grant to GROUPS / service principals, never individual users
--   * grant at SCHEMA level -> tables dbt rebuilds or adds inherit access
--   * least privilege: only engineering + the load job ever see raw
--   * business users get NO database access; they use the Power BI report
-- =====================================================================

-- Ownership by an admin group, not a person
ALTER CATALOG ev_nz OWNER TO `ev_platform_admins`;

-- Everyone who needs anything must be able to see the catalog
GRANT USE CATALOG ON CATALOG ev_nz TO `ev_ingestion_sp`;
GRANT USE CATALOG ON CATALOG ev_nz TO `ev_dbt_sp`;
GRANT USE CATALOG ON CATALOG ev_nz TO `ev_data_engineers`;
GRANT USE CATALOG ON CATALOG ev_nz TO `ev_data_stewards`;
GRANT USE CATALOG ON CATALOG ev_nz TO `ev_analysts`;
GRANT USE CATALOG ON CATALOG ev_nz TO `ev_powerbi_sp`;

-- ---------- raw: load job writes, dbt reads ----------
GRANT USE SCHEMA, CREATE TABLE, MODIFY, SELECT ON SCHEMA ev_nz.raw TO `ev_ingestion_sp`;
GRANT READ VOLUME, WRITE VOLUME ON VOLUME ev_nz.raw.landing   TO `ev_ingestion_sp`;
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.raw                   TO `ev_dbt_sp`;
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.raw                   TO `ev_data_engineers`;  -- read-only in prod

-- ---------- dbt-managed layers: dbt service principal builds them ----------
GRANT USE SCHEMA, CREATE TABLE, MODIFY, SELECT ON SCHEMA ev_nz.staging      TO `ev_dbt_sp`;
GRANT USE SCHEMA, CREATE TABLE, MODIFY, SELECT ON SCHEMA ev_nz.intermediate TO `ev_dbt_sp`;
GRANT USE SCHEMA, CREATE TABLE, MODIFY, SELECT ON SCHEMA ev_nz.marts        TO `ev_dbt_sp`;
GRANT USE SCHEMA, CREATE TABLE, MODIFY, SELECT ON SCHEMA ev_nz.reference    TO `ev_dbt_sp`;

-- ---------- data stewards: inspect flagged rows ----------
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.staging      TO `ev_data_stewards`;
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.intermediate TO `ev_data_stewards`;
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.marts        TO `ev_data_stewards`;

-- ---------- consumers: marts + reference only ----------
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.marts     TO `ev_analysts`;
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.reference TO `ev_analysts`;
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.marts     TO `ev_powerbi_sp`;   -- dataset refresh identity
GRANT USE SCHEMA, SELECT ON SCHEMA ev_nz.reference TO `ev_powerbi_sp`;

-- Business users: access via Power BI workspace Viewer role (+ RLS on dim_region
-- if a council should only see its own district). No grants here by design.

-- Audit what is granted
SHOW GRANTS ON SCHEMA ev_nz.marts;
