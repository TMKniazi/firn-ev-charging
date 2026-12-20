# Production readiness and access control

Companion to the decision log. *Built* = in the code now. *Designed* = how I would do it on a client project, and why it isn't built for a one-off snapshot.

## 1. Production readiness
| Area | Status | Position |
|---|---|---|
| **Data-quality rules** | Built | Rules don't depend on this batch: nulls, ranges, dates outside the window, coordinates outside NZ, swapped lat/long, duplicates, plug-type/kW limits, statuses. Unknown categories (new motive power, council name) fail a dbt test as a *warning*. `mart_data_quality_summary` recalculates every load. Two fixes are batch-specific and documented: the `AUKLAND` seed row and the Type 1 kW cap. **Next:** volume checks (row count ±x% vs last load) and source freshness. |
| **Schema evolution** | Built (by design) | Raw loads every CSV column as text and every JSON record whole as VARIANT, so new columns or fields are kept. Staging names its columns: an extra column is ignored, while a renamed or removed one **fails loudly**. That's deliberate, because silently loading wrong data is worse. **Next:** Auto Loader with schema evolution plus a rescued-data column. |
| **Load pattern** | Built: full reload | Both sources are full snapshots, so a full reload is correct and simple. **Next:** "incremental" for snapshot sources means **dbt snapshots** (keeping each record's history), not appending rows. This also captures deregistered vehicles and closed chargers, removing the survivor-bias caveat. |
| **Re-runs, duplicate files, interrupted loads** | Built | `CREATE OR REPLACE` is atomic in Delta: an interrupted load leaves the previous version intact, and reloading a file gives the same result. Every raw row records `_source_file` and `_loaded_at`. **Next:** COPY INTO / Auto Loader to track processed files, plus a file checksum. |
| **Reconciliation** | Built | `assert_no_vehicle_rows_silently_dropped` (every raw row is in the fact table or excluded by a named rule) and `assert_mart_reconciles_to_facts` (totals tie out). |
| **dbt tests** | Built | ~50 generic tests and 2 custom ones. Warn = known data issue being handled; error = structural guarantee broken. **Next:** dbt unit tests for the connector parser and the place-name normaliser. |
| **Scheduling and alerts** | Built (light) | dbt Cloud production job running `dbt build`; catalog and lineage metadata refresh on each run. **Next:** schedule it, email on failure, and a Databricks SQL alert on `mart_data_quality_summary` when `pct_affected` crosses a threshold. |
| **Lineage** | Built | dbt Catalog lineage graph plus Unity Catalog's automatic table and column lineage. |
| **Documentation** | Built | A header comment in every model explains *why*. YAML describes models and columns, and `persist_docs` writes them to Unity Catalog comments. README covers the architecture. |
| **DQ visible to users** | Built | Dashboard page "About the data" reads `mart_data_quality_summary`. |
| **Masking** | Built (minimisation) | Public data with no personal information. Engine number, VIN11 and postcode are used only in staging and never reach the marts. **Next:** Unity Catalog column masks / row filters if sensitive fields are added. |
| **Performance** | Deliberately not tuned | The largest table is about 550k rows. **Next:** at scale, liquid clustering on `ta_code, year` (dbt-databricks model config, not Z-ORDER), and predictive optimization for OPTIMIZE/VACUUM. |
| **Retention** | Designed | Keep raw landing files for an agreed period, then archive. Set VACUUM / time-travel retention per layer (long for raw, short for marts) and agree it with the client's records policy. |
| **Stress testing** | Designed | Multiply the register 10–20× with synthetic IDs (national-fleet scale), run `dbt build`, time each model, and check that the spatial join scales. |
| **Environments** | Built (light) | dbt dev/prod targets with a schema macro. **Next:** separate dev/test/prod catalogs, CI running `dbt build` on every pull request (slim CI), Asset Bundles for ingestion jobs. |

## 2. Access control (Unity Catalog)
The project follows Unity Catalog's three-level structure (catalog `ev_nz` → schemas by layer → tables/views). Access is granted to **groups, never individuals**, and **at schema level**, so tables dbt rebuilds or adds inherit permissions automatically. The grants are in `databricks/03_access_control.sql`. They are a design: Free Edition is a single-user workspace, so they can't be exercised there.

| Group / principal | Who | raw | staging / intermediate | marts / reference |
|---|---|---|---|---|
| `ev_ingestion_sp` (service principal) | Load job | Read and write the landing volume, create and modify tables | none | none |
| `ev_dbt_sp` (service principal) | dbt prod job | Read | Create and modify | Create and modify |
| `ev_data_engineers` | Engineers | Full access, **in dev catalog only**. Read-only in prod | same | same |
| `ev_data_stewards` | DQ owners | none | Read (to inspect flagged rows) | Read |
| `ev_analysts` | Analysts, Power BI developers | none | none | Read |
| `ev_powerbi_sp` (service principal) | Power BI dataset refresh | none | none | Read |

**Business users get no database access.** They use the Power BI report, controlled by Power BI workspace roles (Viewer). If a council should see only its own district, Power BI row-level security filters `dim_region` by a user-to-TA mapping. One semantic model serves every audience.

Principles:
- **Least privilege:** nobody outside engineering reads raw.
- **Machine identities for jobs:** service principals run jobs, so no personal tokens sit in production.
- **Ownership:** schemas are owned by an admin group, not a person.
- **Grants in code:** grants are version controlled, either in the SQL file or as dbt `grants` config on the marts.
