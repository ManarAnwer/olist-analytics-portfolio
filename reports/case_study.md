# Case study: turning marketplace data into decisions with a coding agent

**Data:** Olist Brazilian e-commerce (≈100k orders, 9 related tables, 2016–2018) read as a stand-in for a services marketplace, plus a separate randomized ad vs PSA test (588,101 users). **Tools:** DuckDB SQL, Python (pandas, SciPy, statsmodels), Claude Code as the coding agent. **Code and full reports:** [repository README](../README.md).

## How I worked with the agent
The agent wrote every query and test; I set the rules and checked the output. Rules lived in [`CLAUDE.md`](../CLAUDE.md): table grains and keys, 14 known join and data traps, "state H0, test and alpha before looking", "always report effect size and CI". Each analysis ran as plan → my approval → execute → verify, against a read-only database. Checks I required caught real errors that would have reached the conclusions, for example split baskets inflating repeat purchases by 43% (2.82% vs 1.97%) and a timestamp comparison mislabelling 1,291 on-time orders as late. All 11 entries are in the [SQL review log](agent_sql_log.md).

## 1. Do clients come back?
- **Question:** Is growth driven by retention or by acquisition?
- **Method:** Monthly cohorts of 94,697 first-time clients, counted by person (not order ID), with a return defined as a purchase ≥ 24 h after the first, and only full follow-up windows counted.
- **Result:** **1.97%** buy again within 180 days (95% CI 1.85–2.09%); **1.28%** within 90 days. Flat across cohorts; two-thirds of returns happen within 90 days.
- **Recommendation:** Plan growth on acquisition, track 90-day repeat as the single retention KPI, and test a "book again" nudge 30 days after a completed job.

## 2. Do late deliveries lower ratings?
- **Question:** How much does missing the promised date cost in ratings?
- **Method:** 95,560 delivered, reviewed orders; Mann-Whitney test, Cliff's delta, a regression adjusted for region, category, value, month, items and seller, and a pre-planned sensitivity check on when the review was written.
- **Result:** Late orders score **2.02 stars lower** (95% CI −2.06 to −1.98); 62% get 1–2 stars vs 9% on time, rising with days late. But **74.5% of late orders were rated before they arrived**; after delivery the gap is 0.75 stars.
- **Recommendation:** Manage the wait, not only the speed: send a new ETA the moment a job runs late, and request ratings only after a job is complete. Then A/B test the alert.

## 3. What can the data *not* say?
- **Question:** Are Black Friday clients less loyal? Does a late first delivery reduce repeat purchase?
- **Method:** Two pre-registered two-proportion tests with a ±1 pp margin, Holm correction, an equivalence test (TOST) and a power analysis.
- **Result:** Black Friday: +0.15 pp, p = 0.46, **equivalent within ±1 pp**, a clean null. Late first delivery: −0.48 pp (−0.88 to +0.07), p = 0.08, **inconclusive**: a 26% relative drop is still plausible, and detecting it needs ~5,750 late first orders vs 2,548 available.
- **Recommendation:** Judge promotions on acquisition cost alone. Do not call late first jobs harmless; log on-time status for every job and re-test once enough data accrues.

## 4. Do ads cause conversions? (randomized A/B test)
- **Question:** Should the ad campaign keep running, and where is it worth the spend?
- **Method:** Sample ratio and balance checks first, then a two-proportion z-test confirmed by bootstrap and an adjusted logistic model; exposure subgroups labelled exploratory with Benjamini-Hochberg correction.
- **Result:** **+0.77 pp** (2.55% vs 1.79%; 95% CI +0.59 to +0.94), +43% relative, p < 0.001. The lift sits in the heaviest-exposed fifth (+3.80 pp); the other 80% of users show no lift but get 36% of impressions.
- **Recommendation:** Ship. Next, randomize ad frequency for light users (~123k per arm to detect 0.1 pp), and cut the control holdout from 23,524 to ~4,750 users.

## What this shows
Agent output is only useful when someone checks it: the rules, the plan, the reconciliations and the review log are what made these numbers trustworthy. Every result ends in one decision, and a non-significant result is read for what it is, either a real null or an unanswered question.
