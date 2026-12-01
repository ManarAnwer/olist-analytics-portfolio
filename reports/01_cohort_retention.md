# 01 — Do clients come back? Cohort retention

*Source: `sql/02_cohort_retention.sql`, `notebooks/02_cohort_retention.ipynb`. 94,697 first-time clients, cohorts Jan 2017 – Aug 2018, follow-up to 2018-08-22.*

## Decision
Treat this marketplace as acquisition-driven: plan growth on new clients, and track **90-day repeat rate (baseline 1.3%)** as the single retention KPI. Any re-engagement effort should land within the first 90 days, when two-thirds of returns happen.

## Key finding
Only **1.97% of clients buy again within 180 days** (1,083 of 55,068 with a full 180-day follow-up; 95% CI 1.85%–2.09%). Within 90 days it is **1.28%** (95% CI 1.21%–1.37%, n = 75,729).

## Evidence
![Retention heatmap](../notebooks/figures/a1_retention_heatmap.png)
- In any single month after the first purchase, at most 0.7% of a cohort buys again (mean 0.48% in month 1, 0.26% in month 3).
- Retention is flat over time: 180-day rates range from 1.64% to 2.53% across the 13 fully observed cohorts (Jan 2017 – Jan 2018). The cohorts are not identical (chi-square p = 0.012, exploratory), but none breaks out of a 1–3% band.
- Returners come back fast: median 75 days; of the people who return within 180 days, 33% are back within 30 days and 66% within 90.

## Caveats
- **Counting rules matter.** People are counted by `customer_unique_id`; counting `customer_id` gives 0 repeaters. Second orders placed within 24 h are one basket split into several orders, not returns: counting them would report 2.82% instead of 1.97% (`reports/agent_sql_log.md`, entry 2).
- Recent cohorts are not penalised: a rate is shown only when every member had the full window. Follow-up ends 2018-08-22, when daily orders collapse.
- This is products, not services. Home services (repairs, cleaning) recur by nature, so a services marketplace's baseline should be higher; the method transfers, the number does not.

## Next step
On a services marketplace, measure its own 90-day repeat rate by first-job month, then A/B test a single "book again" nudge sent 30 days after a completed job against no nudge.
