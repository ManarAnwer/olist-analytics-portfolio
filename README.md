# Marketplace analytics with a coding agent

**Four decisions from ~100k marketplace orders and a 588k-user randomized A/B test, with every SQL query written by an AI coding agent and checked by me.**

This repository is an end-to-end analysis of the public [Olist Brazilian e-commerce dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (9 related tables, 2016–2018) plus a separate randomized [ad vs PSA marketing test](https://www.kaggle.com/datasets/faviovaz/marketing-ab-testing). I read Olist as a stand-in for a two-sided services marketplace: customers are clients, sellers are providers, reviews are post-job ratings, and delivery delay is time-to-service.

It is built to show three things:

1. **Working with a coding agent daily**, under rules I wrote ([`CLAUDE.md`](CLAUDE.md)) and a plan → approve → execute → verify loop.
2. **Relational data and SQL review**: keys, grains and join traps, and the [log of agent SQL mistakes I caught](reports/agent_sql_log.md).
3. **Statistics that end in a decision**: cohorts, hypothesis tests with effect sizes and CIs, an A/B test read properly, and two null results treated honestly.

**One-page summary:** [`reports/case_study.md`](reports/case_study.md)

---

## The four findings

| # | Question | Answer | Decision |
|---|---|---|---|
| 1 | Do clients come back? | Only **1.97%** buy again within 180 days (95% CI 1.85–2.09%, n = 55,068). | Plan growth on acquisition; track **90-day repeat (1.28%)** as the one retention KPI. |
| 2 | Do late deliveries lower ratings? | Late orders score **2.02 stars lower** (95% CI −2.06 to −1.98); 62% get 1–2 stars vs 9% on time. But **74.5% of late orders were rated before they arrived**. | Treat the promise as a quality KPI and send a new ETA the moment a job runs late: most damage happens while the client waits. |
| 3 | Are promo clients less loyal? Does a late first delivery hurt retention? | Black Friday: **no difference**, equivalent within ±1 pp. Late first delivery: −0.48 pp, **not significant but inconclusive** (underpowered). | Judge promos on acquisition cost alone. Do *not* call late first jobs harmless: log on-time status and re-test at ~6,000 late first jobs. |
| 4 | Do ads cause conversions? (randomized) | **+0.77 pp** (2.55% vs 1.79%, 95% CI +0.59 to +0.94), +43% relative, p < 0.001. The lift sits almost entirely in the heaviest-exposed fifth of users. | Ship the ads; next, randomize ad **frequency** for light users, and shrink the PSA holdout from 23,524 to ~4,750 users. |

### 1. Retention: clients rarely come back
![Cohort retention heatmap](notebooks/figures/a1_retention_heatmap.png)

In no month after the first purchase does more than 0.7% of a cohort buy again, and this holds across all 13 fully observed cohorts (180-day rates 1.64–2.53%). Returners come back fast: two-thirds of 180-day returns happen within 90 days. → [Report](reports/01_cohort_retention.md) · [SQL](sql/02_cohort_retention.sql) · [Notebook](notebooks/02_cohort_retention.ipynb)

### 2. Late deliveries: the damage happens during the wait
![Share of 1–2 star reviews by days late](notebooks/figures/a2_low_scores_by_lateness.png)

The effect is dose-dependent (1–2 star share: 10% early → 32% at 1–3 days late → 80% at 8–14 days) and survives adjustment for state, category, value, month, items and seller (−1.97 stars). The rating survey goes out around the promised date, so most "late" ratings are from clients still waiting; among reviews written after delivery, late still costs 0.75 stars. → [Report](reports/02_late_delivery_reviews.md) · [SQL](sql/03_late_delivery_reviews.sql) · [Notebook](notebooks/03_late_delivery_reviews.ipynb)

### 3. Two null results, read differently
![Both differences with 95% confidence intervals](notebooks/figures/a3_null_results.png)

Both hypotheses, tests and a ±1 pp "smallest effect that matters" were fixed before any outcome was computed (Holm-corrected). Black Friday is a **clean null**: the interval is narrow and centred on zero (TOST p < 0.001). The late-first-delivery result is **not evidence of no effect**: the point estimate is a 26% relative drop, and detecting it at 80% power needs ~5,750 late first orders; the data has 2,548. → [Report](reports/03_null_results.md) · [SQL](sql/04_first_delivery_repeat.sql) · [Notebook](notebooks/04_null_candidates.ipynb)

### 4. A/B test: ads work, but only for heavy users
![Lift by ad-exposure band](notebooks/figures/a4_ab_lift.png)

Randomization checks out (96/4 split, no sample ratio mismatch, exposure balanced, SMD ≤ 0.04). A bootstrap and an adjusted logistic model agree with the z-test. Exploratory: users who saw 34+ ads gain +3.80 pp; the other 80% show no lift (+0.01 pp, −0.12 to +0.13) yet receive 36% of impressions. Ads pay if a conversion is worth more than 3.2 × CPM. → [Report](reports/04_ab_test.md) · [SQL](sql/06_ab_test.sql) · [Notebook](notebooks/06_ab_test.ipynb)

---

## How the agent was used, and checked

Every SQL query and statistical test here was written by **Claude Code** working in this repository. My job was to set the rules, approve each plan before anything ran, and verify the output.

- **Rules up front.** [`CLAUDE.md`](CLAUDE.md) gives the agent the schema with each table's grain and keys, 14 known traps, SQL style (one CTE per step, grain comment, reconciliation checks), statistics rules (state H0, test and alpha first; always report effect size and CI; say "no evidence of a difference", never "trend toward") and a one-page report format.
- **Read-only database.** Every script and notebook opens DuckDB read-only ([`notebooks/sqlutil.py`](notebooks/sqlutil.py)). Notebooks run the exact SQL saved in `sql/`, split on `-- check:` markers, so nothing is copy-pasted.
- **Plan → approve → execute → verify.** Hypotheses, tests, alpha and margins were written into a plan and approved before outcomes were computed. Power was computed from group sizes only.

### SQL review log (highlights)

The full [agent SQL log](reports/agent_sql_log.md) lists 11 entries. "Caught" entries are real issues found during the work; "Demo" entries are deliberate naive-vs-correct runs that size a known trap.

| Issue | Naive result | Correct result | How it was caught |
|---|---|---|---|
| **Split baskets counted as repeat purchases** | 180-day repeat 2.82% | 1.97% | Profiled the gap between 1st and 2nd order: 31% of "second orders" came within 24 h, 269 in the same second |
| **Late flag compared timestamps, not days** | 7,822 late orders | 6,531 | The promised date is stored as midnight, so a 15:00 delivery on the promised day was marked late |
| **Reviews written before delivery** | Late costs 2.02 stars | 0.75 stars after delivery | Planned sensitivity check on review date; changed the recommendation from "deliver faster" to "manage the wait" |
| **A/B subgroup on a during-test variable** | Exposure bands treated as fixed traits | Balance checked; result labelled exploratory | `total_ads` is recorded during the test, so conditioning on it can bias subgroup lifts |
| Follow-up window too long | Ran to 2018-08-31 | Ends 2018-08-22 | Daily orders collapse after 08-22; late buyers had no chance to return |
| Counting people by `customer_id` (demo) | 0 repeat buyers | 2,888 | `customer_id` is new for every order; people are `customer_unique_id` |
| Fan-out joining items then payments (demo) | Revenue R$20.31M | R$16.01M (+26.9% overcount) | Row counts before/after every join ([data quality report](reports/00_data_quality.md)) |

The schema audit ([`reports/00_data_quality.md`](reports/00_data_quality.md)) also corrected two assumptions in the original rules: `review_id` is not a unique key, and an inner join from orders to items silently drops 775 orders carrying R$162.6k of payments.

---

## Reproduce it

Tested end to end on a clean copy with Python 3.13: loading the data and executing all five notebooks takes about a minute and reproduces every printed result.

```bash
git clone <this-repo> && cd <this-repo>
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

# 1. Download the data into data/raw/ (Kaggle account needed), e.g. with the Kaggle CLI:
kaggle datasets download -d olistbr/brazilian-ecommerce   -p data/raw --unzip
kaggle datasets download -d olistbr/marketing-funnel-olist -p data/raw --unzip
kaggle datasets download -d faviovaz/marketing-ab-testing  -p data/raw --unzip

# 2. Build the DuckDB database (one table per CSV)
python scripts/load_data.py

# 3. Execute every notebook and regenerate the figures
bash scripts/run_all.sh

# Optional: the schema and trap checks, with the DuckDB CLI
duckdb -readonly data/olist.duckdb < sql/01_schema_checks.sql
```

You can also download the three datasets by hand from Kaggle and unzip the CSVs into `data/raw/`. Raw data and the database are git-ignored and never committed.

## Repository guide

```
CLAUDE.md                 Rules the agent works under: schema, 14 traps, SQL and stats rules, report format
sql/                      Every query behind a result, numbered, each block named "-- check: <id> <name>"
  01_schema_checks.sql      Keys, grains, orphans, and whether each known trap occurs
  02_cohort_retention.sql   Finding 1
  03_late_delivery_reviews.sql  Finding 2
  04_first_delivery_repeat.sql  Finding 3 (H3a)
  05_naive_vs_correct.sql   Naive vs correct versions of each trap (SQL log)
  06_ab_test.sql            Finding 4
notebooks/                Tests and charts; .py is the source, .ipynb the executed output
  sqlutil.py                Runs saved SQL by check name, read-only
  style.py                  Shared chart style
  figures/                  The four charts above
reports/                  One-page reports: decision, key finding, evidence, caveats, next step
  case_study.md             One-page summary of the whole project
  agent_sql_log.md          Mistakes caught in agent-written SQL
  00_data_quality.md        Schema audit (+ full query output)
scripts/
  load_data.py              CSVs -> data/olist.duckdb (never modifies raw files)
  build_notebook.py         Builds and executes a notebook from its .py source
  run_all.sh                Runs every notebook in order
data/raw/                 Kaggle CSVs go here (git-ignored)
```

## Limits worth knowing

- The data is 2016–2018, Brazilian, and about products shipped by carriers, not services delivered in person. The methods transfer; the numbers do not.
- Findings 1–3 are observational. Finding 4 is randomized, but its subgroup result is exploratory.
- The A/B dataset has no timestamps, so novelty effects and early peeking cannot be checked.

## Data and licence

Olist datasets: © Olist, released on Kaggle under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). Marketing A/B dataset: Kaggle, faviovaz/marketing-ab-testing. Neither is redistributed here.
