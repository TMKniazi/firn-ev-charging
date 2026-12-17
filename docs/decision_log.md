# Decision log
*Target length: 1–2 pages. Replace every [bracket].*

## 1. Use of AI
- **Tools used:** [e.g. Claude, plus a second AI tool for drafting the client email]
- **What I used AI for:**
  - drafting the scoping email
  - a first draft of the dbt project structure and SQL
  - the DAX measure patterns
- **What I did without AI:**
  - data profiling and reading the results
  - deciding how to handle each data-quality issue
  - choosing the benchmark
  - writing the answer
  - [add yours]
- **Where I changed or rejected AI output:**
  - I compared two AI drafts of the client email. One suggested focusing only on the current state because "the stations file is a single snapshot". I rejected that: it contradicted the brief's request to show charger growth, and it assumed something about the data before I had profiled it.
  - The AI's first draft of the EV Roam model guessed GeoJSON field names (`properties.name`, `siteId`). Profiling the real file showed a flat array with upper-case keys (`NAME`, `OPERATOR`), so I rewrote the field map.
  - The AI's first draft only *flagged* rows that were identical except for OBJECTID, on the grounds that VIN11 isn't unique. Profiling showed those rows also match on engine number and all 39 other attributes, so I changed the rule to exclude them.
  - The AI's first draft excluded the station with a 2030 opening date. Its connectors are Operative, so I kept the station and treated the date as unknown.
  - [Add at least one code-level example, e.g. "The AI used greatest() for the trend year. greatest() ignores NULLs, so undated stations would have been put in 2015. I caught it and added a NULL guard." or "I changed the duplicate rule after profiling showed …"]

## 2. Framing the problem
The client left the scope to me (Sarah, 17 Dec). I set it as follows:
- **End user:** a national or regional transport planner comparing districts.
- **"Enough":** public charging kW per EV compared with the EU AFIR fleet-based benchmark (1.3 kW per BEV, 0.8 kW per PHEV).
  - Why capacity and not charger count: a 7 kW plug and a 150 kW plug are not equal, and AFIR is a published, defensible standard.
  - EVs per connector is shown as a secondary measure.
- **Demand:** BEV light vehicles. PHEVs are a toggle. Self-charging hybrids are excluded because they never plug in.
- **"Right places":** placement compared with EV registrations and population, by territorial authority. Highway corridor coverage is out of scope (see section 5).

## 3. Key design decisions
| Decision | Chosen | Alternatives rejected | Why |
|---|---|---|---|
| Layering | raw → staging → intermediate → marts in one catalog | Medallion naming (bronze/silver/gold) | Same idea. dbt's naming makes each layer's purpose explicit. |
| Raw typing | All STRING / VARIANT | Schema inference on load | Inference silently nulls bad values, and I want to *count* them. |
| DQ handling | Flag in staging, exclude in intermediate | Filter in staging | Every exclusion can be counted. `mart_data_quality_summary` produces the DQ log numbers. |
| Location of chargers | Point-in-polygon on coordinates (Databricks spatial SQL) | Parse address text | Addresses are free text. Coordinates are the reliable field. |
| Coastline gaps | Nearest TA, flagged | Drop unmatched stations | Generalised boundaries cut off wharves and beachfronts. Dropping them would under-count supply. |
| Ratios | DAX measures over additive mart columns | Stored ratios | Stored ratios can't be added up across regions (averaging ratios is wrong). |
| Environments | dbt dev/prod via targets and schema macro; dbt tests as the gate | Separate workspaces, Asset Bundles | They add setup time and don't change the answer. See section 6. |
| Power BI mode | Import | DirectQuery | Static snapshot, fast, no warehouse cost while viewing. |
| Extra data | Stats NZ TA boundaries plus population | Traffic counts, regional council boundaries | Needed for the spatial join and per-capita measures. TA level matches the register's TLA field. |

## 4. Assumptions
- Both source files are snapshots at 31 May 2026. 2026 is a part year.
- The register holds the vehicles on it at the snapshot. Earlier years are reconstructed from first registration dates, so vehicles that left the fleet are missing. This gives a slight over-statement of growth (survivor bias).
- EV Roam is assumed to list all public chargers. Private and home charging is not covered.
- A vehicle's location is its registered address (TLA). Fleet and lease vehicles registered at head offices inflate Auckland and Wellington.
- Range-extender EVs are counted as PHEVs.
- [add yours after profiling]

## 5. Limitations and what I'd do on a real client project
- **Workshop first:** agree the end user, the decision and the benchmark with stakeholders before building.
- **Corridor analysis:** measure the distance between fast chargers along state highways using NZTA road network data. That is the second half of "right places".
- **Utilisation data** from operators would show where chargers are actually congested, which ratios alone can't.
- **Production setup:**
  - separate dev/test/prod catalogs with access controls
  - CI that runs `dbt build` on every pull request
  - incremental loads (Auto Loader / COPY INTO)
  - Asset Bundles for ingestion jobs
  - source freshness alerts
- **Data contracts with NZTA:** agree stable field names and types, and add a field for decommissioned chargers.

## 6. How the design adapts to change
| Change | Where it's handled |
|---|---|
| Count PHEVs as demand | Already a toggle. Mapping lives in a seed. |
| Different benchmark | Edit `seeds/charging_benchmarks.csv`. |
| Finer geography (SA2 / suburb) | Swap the boundary file. Spatial join unchanged. |
| Monthly refresh | Make the facts incremental and schedule a dbt Cloud job. |
| Different "fast" threshold | One dbt variable (`fast_charger_min_kw`). |

---

## Appendix A: Production readiness
*Built = in the code now. Designed = how I would do it on a real client project, and why it isn't built for a one-off snapshot.*

| Area | Status | Position |
|---|---|---|
| **Data-quality rules** | Built | Rules don't depend on this batch: nulls, ranges, dates outside the window, coordinates outside NZ, swapped lat/long, duplicates, plug-type/kW limits, statuses. Unknown categories (new motive power, council name) fail a dbt test as a *warning*. `mart_data_quality_summary` recalculates every load. Two fixes are batch-specific and documented: the `AUKLAND` seed row and the Type 1 kW cap. **Next:** volume checks (row count ±x% vs last load) and source freshness. |
| **Schema evolution** | Built (by design) | Raw loads every CSV column as text and every JSON record whole as VARIANT, so new columns or fields are kept. Staging names its columns: an extra column is ignored, while a renamed or removed one **fails loudly**. That's deliberate, because silently loading wrong data is worse. **Next:** Auto Loader with schema evolution plus a rescued-data column. |
| **Load pattern** | Built: full reload | Both sources are full snapshots, so a full reload is correct and simple. **Next:** "incremental" for snapshot sources means **dbt snapshots** (keeping each record's history), not appending rows. This also captures deregistered vehicles and closed chargers, removing the survivor-bias caveat. |
| **Re-runs, duplicate files, interrupted loads** | Built | `CREATE OR REPLACE` is atomic in Delta: an interrupted load leaves the previous version intact, and reloading a file gives the same result. Every raw row records `_source_file` and `_loaded_at`. **Next:** COPY INTO / Auto Loader to track processed files, plus a file checksum. |
| **Reconciliation** | Built | `assert_no_vehicle_rows_silently_dropped` (every raw row is in the fact table or excluded by a named rule) and `assert_mart_reconciles_to_facts` (totals tie out). |
| **dbt tests** | Built | ~50 generic tests and 2 custom ones. Warn = known data issue being handled; error = structural guarantee broken. **Next:** dbt unit tests for the connector parser and the place-name normaliser. |
| **Scheduling and alerts** | Configured | dbt Cloud prod job running `dbt build`, with email on failure and docs generated each run. **Next:** a Databricks SQL alert on `mart_data_quality_summary` when `pct_affected` crosses a threshold. |
| **Lineage** | Built | dbt docs lineage graph plus Unity Catalog's automatic table and column lineage. |
| **Documentation** | Built | A header comment in every model explains *why*. YAML describes models and columns, and `persist_docs` writes them to Unity Catalog comments. README covers the architecture. |
| **DQ visible to users** | Built | Dashboard page "About the data" reads `mart_data_quality_summary`. |
| **Masking** | Built (minimisation) | Public data with no personal information. Engine number, VIN11 and postcode are used only in staging and never reach the marts. **Next:** Unity Catalog column masks / row filters if sensitive fields are added. |
| **Performance** | Deliberately not tuned | The largest table is about 550k rows. **Next:** at scale, liquid clustering on `ta_code, year` (dbt-databricks model config, not Z-ORDER), and predictive optimization for OPTIMIZE/VACUUM. |
| **Retention** | Designed | Keep raw landing files for an agreed period, then archive. Set VACUUM / time-travel retention per layer (long for raw, short for marts) and agree it with the client's records policy. |
| **Stress testing** | Designed | Multiply the register 10–20× with synthetic IDs (national-fleet scale), run `dbt build`, time each model, and check that the spatial join scales. |
| **Environments** | Built (light) | dbt dev/prod targets with a schema macro. **Next:** separate dev/test/prod catalogs, CI running `dbt build` on every pull request (slim CI), Asset Bundles for ingestion jobs. |

## Appendix B: Access control (Unity Catalog)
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
