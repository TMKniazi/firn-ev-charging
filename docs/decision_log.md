# Decision log

## 1. How I framed the question
Sarah left the scope to me (17 Dec), so I set it as:
- **End user:** a transport planner comparing districts across New Zealand.
- **"Enough":** public charging capacity (kW) per EV, against the EU AFIR benchmark of 1.3 kW per battery EV (0.8 kW per plug-in hybrid). Capacity beats charger count because a 7 kW plug and a 150 kW plug are not equal.
- **Demand:** battery EVs (light vehicles). Plug-in hybrids are a toggle, because they mostly charge at home. Self-charging hybrids are excluded; they never plug in.
- **"Right places":** capacity compared with EVs and population, by district (Stats NZ territorial authority).

## 2. Key design decisions
| Decision | Why |
|---|---|
| **Layers: raw → staging → intermediate → marts** (Databricks + dbt) | Each layer has one job. Raw is untouched, staging cleans, intermediate applies business logic, marts serve Power BI. |
| **Raw loads everything as text / JSON** | Bad values are kept, so they can be counted rather than silently lost. New columns are kept automatically. |
| **Flag data-quality issues, don't filter them early** | Every exclusion is named and counted. The DQ log and dashboard page 4 come straight from the pipeline. |
| **Place chargers by coordinates (spatial join), not address** | Addresses are free text; coordinates are reliable. |
| **Ratios calculated in Power BI, not stored** | Averaging stored ratios across districts gives the wrong national figure. |
| **Stats NZ boundaries + population as the extra source** | Needed for the spatial join and per-person measures. Joined on official council codes, not names. |
| **Dev and prod separated in dbt; production job in dbt Cloud** | Same code, separate schemas. Kept light: full environments would add setup time without changing the answer. |

## 3. Assumptions and limitations
- Both files are snapshots at 31 May 2026; 2026 is a part year.
- Only vehicles and chargers that still exist are in the data, so past years are slightly understated.
- EV Roam is light on slower AC chargers (87% of listed kW is fast DC), so counts of charge points look worse than reality.
- Vehicles are counted at their registered address: fleet vehicles sit at head offices.
- Home charging and real charger usage aren't in the data.
- Connectors marked Inoperative or Unknown don't count as supply.

## 4. Use of AI
**Used for:** first drafts of the SQL, dbt models, tests and DAX; profiling the data; an independent Python cross-check of the results; step-by-step tool setup.

**Done by me:** the scoping decisions (agreed with the client); how to handle each data issue; running and debugging every step; checking every figure against the pipeline's output.

**Where I changed or rejected AI output (examples):**
1. **Scoping email:** rejected one AI tool's advice to drop the charger-growth trend. It contradicted the brief.
2. **Duplicate rule:** changed from "flag" to "exclude" after profiling showed the rows matched on all 39 attributes, including engine number.
3. **Databricks Genie's quick fix:** declined it, because it would have renamed raw columns and broken the model. Used column mapping instead.
4. **Date bug:** a `greatest()` call would have put undated chargers in 2015. Added a guard.
5. **Benchmark mismatch:** spotted the district table using the BEV + PHEV benchmark while the headline uses BEV only. Fixed in the dbt model and rerun.

## 5. On a real client project I would also
- Run a stakeholder workshop to agree the decision and the benchmark first.
- Add highway-corridor analysis (distance between fast chargers) and operator usage data.
- Load incrementally with history (dbt snapshots), add CI on every change, and set up alerts.
- Agree a data contract with NZTA, e.g. adding a decommissioned-charger field.

Full production-readiness review and access-control design: `docs/production_readiness.md`.
