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
