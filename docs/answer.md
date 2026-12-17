# The answer
*Figures come from running the pipeline's rules locally on the delivered files. Confirm them against the dashboard after `dbt build`.*

## Short answer (national, at 31 May 2026)
- **For battery EVs, there is just about enough public charging capacity.** NZ has about **132,000 kW** of operative public charging for **95,576 BEVs**. That is **1.38 kW per BEV**, against the EU AFIR benchmark of 1.3 kW per BEV (**106%**).
- **Counting plug-in hybrids too, there isn't.** Adding 47,117 PHEVs at 0.8 kW each brings capacity down to **82%** of the benchmark.
- **By charger count, NZ looks thin: 51 BEVs per public connector.** The EU's older rule of thumb is 10 EVs per charge point. The two measures disagree because EV Roam is mostly fast DC charging (87% of kW): NZ has fewer plugs, but more powerful ones.

## Has supply kept up with demand?
Based on dated stations only (91 sites have no opening date):

| Year | BEVs | kW per BEV | % of AFIR benchmark |
|---|---|---|---|
| 2018 | 7,377 | 1.40 | 108% |
| 2020 | 16,176 | 1.44 | 111% |
| 2022 | 44,950 | 0.84 | 65% |
| 2023 | 70,824 | 0.74 | 57% |
| 2025 | 87,576 | 1.06 | 82% |
| 2026 (May) | 95,576 | 1.01 (1.38 incl. undated) | 78% (106% incl. undated) |

**What the trend shows:**
- Supply kept pace until about 2021.
- BEV registrations then surged: 2023 was the biggest year by far, at 121k electrified vehicles including hybrids.
- Charger roll-out fell behind. Capacity per BEV dropped to about half the benchmark in 2023.
- Since 2024, charger build-out has outpaced slowing EV sales, and the gap has been closing.

## Are chargers in the right places?
**Partly. The network is built for travel between towns, not for the cities where most EVs are.**

Below, "% of benchmark" means public kW compared with what the EU AFIR benchmark requires for that district's BEVs.

| District | Share of NZ BEVs | Share of public kW | % of benchmark |
|---|---|---|---|
| Auckland | 44% | 25% | 59% |
| Christchurch City | 11% | 7% | 70% |
| Wellington City | 7% | 3% | 51% |
| Dunedin City | 2% | 1% | 55% |
| Palmerston North City | 1.5% | 0.3% | 21% |
| Upper Hutt City | 0.8% | 0.2% | 23% |
| Porirua City | 1.3% | 0.4% | 29% |

- **Every one of the 67 districts has at least one public charger.**
- **Highway and tourism districts have far more capacity than local EV ownership needs.** Examples: Kaikoura, Ruapehu, Waitomo, Hauraki, Waitaki and Mackenzie, all at 10–85 times the benchmark. These chargers serve people driving through, which is the correct design for a fast-charging corridor network.
- **The gap is in the main cities,** which hold most of the EVs and have the least capacity per EV. The most under-served are Palmerston North, Upper Hutt, Porirua, Wellington City, Dunedin and Auckland.
- **Caveat:** urban EV owners charge mostly at home, and EV Roam under-records urban AC/destination chargers. So the urban shortfall is real for drivers without off-street parking, but it is overstated for everyone else.

## How confident am I?
| Aspect | Confidence | Why |
|---|---|---|
| National EV count | High | Official register. 0.13% of rows excluded or adjusted |
| Fast-charging supply | Medium–High | EV Roam has good coverage of fast DC. 100 connector groups excluded as not operative |
| AC / destination supply | Low | EV Roam lists only 431 operative AC connectors. Many AC chargers are probably missing, so count-based ratios look worse than reality |
| Trend over time | Medium | 14% of sites (27% of kW) have no opening date. Decommissioned sites are missing |
| Regional placement | Medium | Vehicles counted at registered address, so fleets sit at head offices. Home charging unknown |
| "Enough" | Depends on benchmark | Meets AFIR for BEVs, not with PHEVs; far below the count-based rule. AFIR is a European target. [Check whether NZ has its own target] |

## What would increase confidence
- Charger utilisation and queueing data from operators: the real test of "enough".
- A complete AC charger inventory (EECA data), to fill the coverage gap in EV Roam.
- Distances between fast chargers along state highways.
