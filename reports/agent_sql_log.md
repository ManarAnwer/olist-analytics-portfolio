# Agent SQL log — traps hit and how they were caught

*Evidence for requirements 1 (daily use of a coding agent) and 2 (checking the SQL an agent writes). Every SQL query and test in analyses 01–04 was written by Claude Code (the agent) under a plan that I approved first. Numbers in rows 1–8 come from `notebooks/05_naive_vs_correct.ipynb` and `sql/05_naive_vs_correct.sql`; rows 9–11 from `notebooks/06_ab_test.ipynb` and `sql/06_ab_test.sql`.*

**How to read this log.** "Caught" entries are real issues found while drafting this analysis, by the sanity checks that CLAUDE.md requires. "Demo" entries are deliberate naive-vs-correct comparisons for known traps, run to show how large the error would have been. They are labelled so that no demo is passed off as a real slip.

| # | Type | Trap | Naive result | Correct result | How it was caught |
|---|---|---|---|---|---|
| 1 | Demo | Counting people by `customer_id` (trap 1) | 0 repeat buyers | 2,888 repeat buyers | Known trap; CLAUDE.md rule |
| 2 | **Caught** | **Split baskets counted as repeat purchases** | 180-day repeat 2.82%; 90-day 2.04% | 1.97%; 1.28% | Profiled the gap between 1st and 2nd order before trusting the cohort query: 896 of 2,888 "second orders" (31%) came within 24 h, 269 in the same second |
| 3 | **Caught** | **Late flag compared timestamps, not days** | 7,822 late orders | 6,531 late orders | `DESCRIBE orders` showed the estimate is a TIMESTAMP; a check found 0 estimates with a time part, so `delivered > estimated` marks a 15:00 delivery on the promised day as late. 1,291 on-time orders (16.5% of the naive "late" group) were mislabelled |
| 4 | **Caught** | Follow-up window ran to 2018-08-31 (trap 6 default) | 9 extra days of "follow-up" | Follow-up ends 2018-08-22 | Daily order counts: ~250/day until 08-22, then 144, 99 … 1 by 08-31. Clients buying in those days had no real chance to return yet |
| 5 | Demo | Averaging reviews after joining `order_items` (traps 2 and 3) | 112,372 rows, mean 4.032 | 98,673 orders, mean 4.086 | Row count before/after the join. The bias has a direction: multi-item orders score 3.60 vs 4.16 for single-item ones, so the fan-out drags the mean down |
| 6 | **Caught** | **Reviews written before delivery** (data-generating trap, not a SQL bug) | Late costs 2.02 stars | Of which 0.75 stars remain among reviews written after delivery | Sensitivity check planned in A2: 74.5% of late orders were reviewed before they arrived, vs 0.2% of on-time ones. This changed the recommendation from "deliver faster" to "manage the wait" |
| 7 | **Caught** | Zero cells missing from the cohort heatmap | Jan 2017, month 9 rendered as "not observed" | Rendered as 0.0% | Looking at the chart. SQL emits no row for a month with no returners. Fixed by filling 0 only for months that are fully observed |
| 8 | **Caught** | Tooling: SQL runner split files on `;` | Query failed (a `;` inside a comment) | Split on `-- check:` markers instead | Error on first run. The fix means notebooks execute the exact SQL saved in `sql/`; nothing is copy-pasted |
| 9 | Demo | A/B: reading the dose-response inside the ad group only | Heavy users convert at 9.8% vs 0.75% for the rest: "ads add 9.1 pp for heavy users" | Randomized lift within heavy users is 3.8 pp (PSA heavy users already convert at 6.0%) | Compare ad vs PSA **inside** each exposure band. Heavy users convert more with or without ads (`notebooks/06_ab_test.ipynb`, section 5) |
| 10 | **Caught** | A/B: subgroup on a during-test variable | Exposure bands treated as fixed user traits | Bands checked for balance (19.9% vs 19.8% heavy in each arm), and the subgroup result labelled exploratory | `total_ads` is recorded during the test. Conditioning on it can bias subgroup lifts, so the balance check ran before any subgroup was read |
| 11 | **Caught** | Tooling: CSV path in `sql/06_ab_test.sql` (check 6.2) is relative | Check 6.2 fails when run from `notebooks/` | The notebook switches to the project root before running it | Spotted on the first manual run, which only worked from the project root; fixed before the notebook was built |

## Guardrails that held throughout
- The database was opened read-only in every script and notebook (`notebooks/sqlutil.py`).
- Every analysis query aggregates to order or person level before joining (trap 2). Each notebook asserts that rows = distinct keys = a direct count before any test runs.
- Hypotheses, tests, alpha and the ±1 pp margin were posted in the plan and approved before any outcome was computed. Power for H3a was computed from group sizes only.

## Added to CLAUDE.md as traps 11–14 (approved 2026-12-01)
11. **Split baskets:** a second order within 24 h of the first is usually the same basket. Require ≥ 24 h for a "return".
12. **Late = calendar day:** `order_estimated_delivery_date` is a date stored as midnight. Compare `::DATE` values.
13. **Reviews before delivery:** 74.5% of late orders are reviewed before arrival. Any rating-vs-delivery analysis needs a sensitivity check on `review_creation_date`.
14. **Follow-up end:** daily orders collapse after 2018-08-22. Use 2018-08-23 as the end of observation for retention.
