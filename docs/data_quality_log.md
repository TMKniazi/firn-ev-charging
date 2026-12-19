# Data quality log
Counts come from `ev_nz.marts.mart_data_quality_summary`, produced by the pipeline on every run, and were cross-checked against an independent local profile of the files. National totals matched exactly (95,576 BEV · 47,117 PHEV · 633 sites · 1,871 operative connectors · 1,094 fast · 132,216 kW). The summary counts staging rows, which by design still include duplicates; that is why some counts are one higher than the deduplicated figures quoted below (e.g. 695 vs 694 missing TLA).

**Handling key:**
- **Fixed:** corrected in the pipeline.
- **Excluded:** removed from counts, still flagged in staging.
- **Flagged:** kept and marked so it can be filtered.
- **Accepted:** kept as is, with the impact explained.

## Source row counts
| Source | Raw rows | Result |
|---|---|---|
| Motor Vehicle Register | 549,665 | 549,013 after removing duplicates. Demand (light vehicles): 95,576 BEV, 47,117 PHEV |
| EV Roam stations | 634 sites, 1,248 connector groups, 1,989 connectors | 633 sites. 1,871 operative connectors (1,094 fast), 132,216 kW |
| Stats NZ TA boundaries | 68 | 67 TAs (excludes 999 Area Outside TA). All 634 stations matched by point-in-polygon; every register TLA name matched (after AUKLAND fix) |
| Stats NZ population | 1,068 (89 areas x 12 years) | 804 TA-year rows. Auckland local boards and NZ total dropped by design; all 67 TAs match on code |

## Vehicle register issues
| # | Issue | How found | Handling | Rows | % | Impact |
|---|---|---|---|---|---|---|
| V1 | Rows identical on all 39 attributes (including engine number and VIN11); only OBJECTID differs | Content hash excluding OBJECTID (P7) | **Excluded** (likely duplicates) | 652 | 0.12% | Small. 834 of the 991 rows involved are BEVs, so this matters slightly more for demand |
| V2 | Motive power `Electric ` (mixed case, trailing space) alongside `ELECTRIC` | Value counts (P3) | **Fixed**: trim and upper-case | 300 | 0.05% | These would otherwise drop out as unmapped BEVs |
| V3 | Self-charging hybrids (PETROL HYBRID) are 73% of the file | P3 | **Excluded** from demand by design | 400,655 | 73% | Never use public chargers |
| V4 | TLA misspelt `AUKLAND` | Value counts (P6) | **Fixed** via `tla_name_overrides` seed | 200 | 0.04% | Kept in Auckland |
| V5 | Blank TLA | P6 / P8 | **Fixed** from postcode where ≥ 90% of other vehicles with that postcode share one TLA. The rest go to region 'Unknown' (still in national totals) | 694 blank: 135 fixed, 559 Unknown | 0.13% | 550 of the blanks have postcode `0`, so they can't be recovered |
| V6 | Postcode `0` used as a placeholder | Pattern check | **Accepted**. Never used for location | 29,183 | 5.3% | None (TLA is the location field) |
| V7 | Non-light vehicle types with a plug (forklifts recorded as mobile machines, mopeds, buses, motorcycles) | P4 | **Excluded** from demand. Different charging needs | 5,588 plug-in vehicles | 1.0% | Fewer EVs counted |
| V8 | Fleet / rental / taxi BEVs registered at head offices | VEHICLE_USAGE | **Accepted**, stated as a caveat | 2,533 BEVs | 2.7% of BEVs | Slightly inflates Auckland and Christchurch |
| V9 | Registration date validity (year 2015 to May 2026, month 1–12) | P5 | Checked: **no issues** | 0 | | Rule kept as a guard for future loads |
| V10 | Duplicate or non-numeric OBJECTID | P7 | Checked: **no issues** | 0 | | Test kept |
| V11 | Survivor bias: vehicles that have left the fleet are absent | Domain knowledge | **Accepted** | n/a | | Early-year fleet slightly understated |

## EV Roam issues
| # | Issue | How found | Handling | Rows | Impact |
|---|---|---|---|---|---|
| E1 | Duplicate station: "Albany" listed twice (same coordinates and connectors; operator written "ChargeNet NZ" vs "Chargenet NZ"; second GlobalID looks synthetic) | Name + location (S4) | **Excluded** (later record) | 1 site | Would double count 1 fast site |
| E2 | Operator spelt two ways ("ChargeNet NZ" / "Chargenet NZ") | S7 | **Fixed**: upper-case | 1 | Operator totals correct |
| E3 | Latitude and longitude swapped (station 644767) | Bounding-box check (S3) | **Fixed**: swapped back | 1 | Otherwise lost from the map and spatial join |
| E4 | First operational date = 14/08/2030 (bp Flat Bush) | S6 | **Fixed**: date set to unknown, station kept (its connectors are Operative) | 1 | Not shown on the trend |
| E5 | Missing first operational date | S6 | **Accepted**: counted in current totals, left off the timeline | 91 sites (14%), 35,388 kW | Trend lines use dated sites only, so 2026 "dated" kW understates by about 27% |
| E6 | `numberOfConnectors` = 40 but the list itemises 4 (bp Lincoln Road) | List vs field comparison | **Fixed**: itemised list used | 1 | Avoids +36 phantom connectors |
| E7 | Connectors labelled DC with AC plug types (e.g. "DC, 3 kW, Type 2 Tethered") | kW vs current type | **Fixed**: AC/DC taken from the plug type | 94 groups | None counted as fast. Correct AC/DC split |
| E8 | Type 1 plug rated 32 kW (Ormiston Town Centre). Type 1 maximum is 7.4 kW; probably amps entered as kW | Plug standard limits | **Fixed**: capped at 7.4 kW | 1 group (4 plugs) | −98 kW |
| E9 | DC connectors at 7–16 kW with CCS/CHAdeMO plugs | DC < 20 kW check | **Flagged**, accepted. Not counted as fast | 4 groups | Minor |
| E9b | AC connectors above 43 kW | AC limit check | **Flagged**, accepted | 10 groups | Minor; kW counted as stated |
| E10 | Connector status Inoperative | Status parse | **Excluded** from supply | 72 groups | Reduces supply |
| E11 | Connector status Unknown (mostly 2016 Vector records) | Status parse | **Excluded** from supply: drivers can't rely on them | 28 groups | Reduces supply slightly |
| E12 | Different listings within ~30 m of each other (e.g. an old Vector record and a newer ChargeNet record at the same Newmarket substation) | Proximity self-join | **Flagged**, accepted. Can't tell whether it's an upgrade or two separate chargers | 28 sites | Possible double count. Many of the old records are Unknown/Inoperative, so already excluded from supply |
| E13 | Coverage: EV Roam is 87% fast-DC by kW and has only 431 operative AC connectors | Profiling | **Accepted**, stated as a major caveat | n/a | Destination/AC charging is under-represented, so "EVs per charge point" looks worse than reality |
| E14 | Survivor bias: decommissioned chargers are absent | Domain knowledge | **Accepted** | n/a | Early-year supply slightly understated |
