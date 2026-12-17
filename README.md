# NZ EV charging: is supply keeping up, and is it in the right places?

FIRN case study. An ELT pipeline that brings together:
- the NZTA Motor Vehicle Register
- NZTA EV Roam charging stations
- Stats NZ Territorial Authority (TA) boundaries and population

It uses **Databricks** for storage and compute, **dbt Cloud** for transformation and **Power BI** for the dashboard.

## Architecture

```
 Landing volume            raw                staging (views)          intermediate (tables)        marts (tables)            Power BI
 ─────────────      ──────────────────     ─────────────────────    ─────────────────────────    ─────────────────────    ───────────
 MVR .csv      ──►  raw.mvr_vehicles   ──► stg_mvr__vehicles     ──► int_vehicles_classified ──► fct_vehicle_registrations
 EV Roam .json ──►  raw.evroam_stations──► stg_evroam__stations  ──► int_stations_located    ──► fct_charging_stations     ──► Import
                                       └─► stg_evroam__connectors┘                               dim_region, dim_year          model
 Stats NZ .csv ──►  raw.statsnz_*      ──► stg_statsnz__*        ──► int_regions                 mart_supply_demand_by_region_year
                                                                     int_region_population_by_year mart_region_current_state
                    seeds: motive_power_mapping, tla_name_overrides, charging_benchmarks          mart_data_quality_summary
```

| Layer | What happens | Rule |
|---|---|---|
| raw | Files loaded as delivered (STRING / VARIANT) with load metadata | Never cleaned, so data-quality issues stay measurable |
| staging | Rename, cast, standardise text, repair swapped coordinates, add `dq_*` flags | One row in = one row out. **No rows dropped.** |
| intermediate | Deduplicate, classify powertrain, match location to TA (spatial join), aggregate connectors | Every exclusion is a named flag |
| marts | Star schema: additive facts plus pre-shaped marts for Power BI | Ratios are computed in DAX, not stored |

## How to run

### 1. Databricks (Free Edition)
1. SQL editor → run `databricks/00_setup.sql`. This creates the catalog, the `raw` schema and the landing volume, and checks that spatial SQL works.
2. Catalog Explorer → `ev_nz.raw.landing` → **Upload** the four files. Exact names are listed in `00_setup.sql`.
3. Run `databricks/01_ingest_raw.sql`. Record the row counts.
4. Run `databricks/02_profile.sql` in blocks. The vehicle register (P) and station (S1–S2) checks go now. Write findings into `docs/data_quality_log.md`. The S3–S7 checks run on the staging views, so they come after step 2.

### 2. dbt Cloud
1. New project → connection **Databricks**:
   - hostname and HTTP path from your SQL warehouse
   - catalog `ev_nz`
   - a personal access token
2. Connect the GitHub repo and set the project subdirectory to `dbt/`.
3. **Development** credentials: schema `dbt_<yourname>`. Your dev models build into `dbt_<yourname>_staging`, `dbt_<yourname>_marts` and so on.
4. Run:
   ```
   dbt deps
   dbt seed
   dbt build
   ```
5. **Production:** create a Deployment environment, name the target `prod`, and add a job running `dbt build`. Prod writes to `staging` / `intermediate` / `marts` (see `macros/generate_schema_name.sql`). Power BI reads only from prod.
6. Optional: `dbt docs generate` to get the lineage graph for the interview.

### 3. Power BI
Follow `powerbi/dashboard_spec.md` and paste the measures from `powerbi/measures.dax`.

## Status of source mappings
| What | Status |
|---|---|
| EV Roam field names, JSON shape, date format, connector list format | **Confirmed** against the delivered file |
| Motive-power values (`ELECTRIC`, `Electric `, `PLUGIN PETROL HYBRID`, `PETROL HYBRID`) | **Confirmed**, all mapped |
| Register TLA names (incl. `AUKLAND` typo) | **Confirmed**, override seed updated |
| Stats NZ population (ADE TALB 2015-2026, total age/sex) | **Confirmed**. All 67 TAs match on code |
| Stats NZ TA 2025 boundaries (68 rows, WKT, EPSG:4326, column names) | **Confirmed**. All 634 stations fall inside a TA; all register TLA names match |

## Key definitions
- **Demand:** light vehicles (passenger cars, vans and utes). BEVs are the main measure. PHEVs (including range extenders) are shown as a scenario. Self-charging hybrids are excluded because they never plug in.
- **Supply:** operative public connectors and their kW. "Fast" means DC at 50 kW or above.
- **Benchmark:** the EU AFIR fleet-based target, 1.3 kW of public charging per BEV plus 0.8 kW per PHEV.
- **Place:** Stats NZ territorial authority (67 districts and cities), assigned by the station's coordinates.
