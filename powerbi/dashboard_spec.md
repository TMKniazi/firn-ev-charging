# Power BI dashboard: build guide

## 1. Connect
1. In Databricks: **SQL Warehouses → your serverless warehouse → Connection details**. Copy *Server hostname* and *HTTP path*.
2. Create a personal access token (**Settings → Developer → Access tokens**).
3. Power BI Desktop: **Get data → Azure Databricks** (works for any Databricks host). Paste the hostname and HTTP path. Choose **Import**. Authenticate with **Personal Access Token**.
4. Select from catalog `ev_nz`:
   - `marts`: `dim_region`, `dim_year`, `fct_vehicle_registrations`, `fct_charging_stations`, `mart_supply_demand_by_region_year`, `mart_region_current_state`, `mart_data_quality_summary`
   - `reference`: `charging_benchmarks`

**Why Import, not DirectQuery?** The data is a fixed snapshot of a few hundred thousand rows. Import is faster and doesn't need the warehouse running while someone views the report. On a live client feed, I'd consider DirectQuery or a scheduled refresh.

## 2. Model (star schema)
| From (one) | To (many) | Key |
|---|---|---|
| dim_region | mart_supply_demand_by_region_year | ta_code |
| dim_region | fct_vehicle_registrations | ta_code |
| dim_region | fct_charging_stations | ta_code |
| dim_region | mart_region_current_state | ta_code (1:1) |
| dim_year | mart_supply_demand_by_region_year | year |
| dim_year | fct_vehicle_registrations | registration_year |
| dim_year | fct_charging_stations | trend_year |

- All relationships are single-direction, from the dimension to the fact table.
- Add the disconnected table `Demand Scenario` (see `measures.dax`).
- Make a `_Measures` table and paste the measures.
- Hide the raw numeric columns so users only see measures.
- Mark `dim_region[ta_name]` as *Category: Place* (data category for maps).

## 3. Pages
Every page has the **Demand scenario** slicer (BEV only / BEV + PHEV) at top right, and the `Data As At` text in the footer.

### Page 1: The answer (overview)
- **Headline card:** the `[Headline]` measure, plus one sentence you write after seeing the results.
- **KPI cards:**
  - EV Fleet (scenario)
  - Public Connectors
  - Fast Connectors
  - Public kW
  - kW per EV (with AFIR 1.3 shown in the subtitle)
  - AFIR Attainment %, conditionally coloured: red below 50%, amber 50–99%, green 100% and above
- **Small bar chart:** count of TAs by `mart_region_current_state[supply_status]`.

### Page 2: Has supply kept up? (trend, 2015–2026)
- **Line chart, dual axis:** EV Fleet (scenario) vs Public Connectors (dated), by `dim_year[year_label]`.
- **Column chart:** New EVs in Year vs New Connectors in Year (dated).
- **Line chart:** kW per EV (dated), with a constant line at 1.3 (AFIR). This is the key chart: is the line rising or falling?
- **Line chart:** EVs per Connector (dated).
- **Footnote:** "2026 is to 31 May. Stations with no opening date are excluded from trend lines (n = …). Vehicle counts are vehicles still on the register at 31 May 2026."

### Page 3: Are chargers in the right places?
- **Azure Maps visual**, two layers:
  - Stations from `fct_charging_stations`: latitude/longitude, size = `total_kw_operative`, colour = `charger_class`.
  - TA bubbles from `mart_region_current_state` centroids, colour = `relative_status`.
- **Ranking table** from `mart_region_current_state`: ta_name, bev, connectors, public_kw, kw_per_bev, afir_attainment (data bars), bev_per_1000_people, supply_status. Sort ascending by afir_attainment so the worst-served districts come first.
- **Scatter:** x = bev_per_1000_people, y = connectors_per_10k_people, size = bev, details = ta_name. Districts in the top-left are likely tourism or highway corridors; bottom-right are high-EV areas that are under-served.
- **Slicer:** charger_class.

### Page 4: About the data
- **Table:** `mart_data_quality_summary` (dataset, check, handling, rows_affected, pct_affected).
- **Text box:** definitions (BEV, PHEV, fast = DC ≥ 50 kW, AFIR benchmark) and caveats:
  - Home charging isn't in the data.
  - Vehicles are counted by registered address, so fleets sit at head offices.
  - Survivor bias in both datasets.
  - The AFIR benchmark is European and is used here as a reference only.

## 4. Formatting
- Use one accent colour for demand (EVs), one for supply (chargers), and grey for the benchmark.
- No 3D, no pie charts, no gradient backgrounds.
- Number formats: 0.00 for kW per EV, 0% for attainment, thousands separators everywhere.
- Give each visual a plain-English title that states the question it answers, e.g. "Is charging capacity keeping pace with EVs?"
