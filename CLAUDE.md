# Marketplace Analytics — Decision-Focused Analysis

## Purpose
Turn marketplace data into decisions. This project uses the public Olist dataset
as a stand-in for a two-sided services marketplace (clients ↔ providers).
Every analysis must end in ONE clear, actionable recommendation.

Mapping used in all write-ups:
customers → clients · sellers → service providers · product categories → service
categories · customer/seller state → region · reviews → post-job ratings ·
delivery delay → time-to-service.

## Stack & commands
- Engine: DuckDB, file `data/olist.duckdb` (READ-ONLY — never write, update or drop)
- Run SQL: `duckdb data/olist.duckdb -c "<query>"` or `duckdb data/olist.duckdb < sql/<file>.sql`
- Python: pandas, scipy, statsmodels, matplotlib (run with `python -m`)
- Load raw CSVs (only once, by the human): `python scripts/load_data.py`

## Folder rules
- `sql/` — every query that feeds a result is saved here, numbered (`01_funnel.sql`)
- `notebooks/` — statistical tests and charts
- `reports/` — final one-page outputs (`reports/<topic>.md`)
- `data/raw/` — original CSVs, never modified

## Schema (keys and relationships)
| Table | Grain / primary key | Joins |
|---|---|---|
| orders | 1 row per order — `order_id` | `customer_id` → customers |
| customers | 1 row per order-customer — `customer_id` | `customer_unique_id` = real person |
| order_items | 1 row per item — (`order_id`, `order_item_id`) | → orders, products, sellers |
| order_payments | 1 row per payment — (`order_id`, `payment_sequential`) | → orders |
| order_reviews | 1 row per (`review_id`, `order_id`); `review_id` alone is NOT unique, and some orders have 2–3 reviews | → orders |
| products | `product_id` | category → category_translation |
| sellers | `seller_id` | `seller_zip_code_prefix` |
| geolocation | MANY rows per zip prefix | aggregate before joining |
| category_translation | `product_category_name` | English names |
| mql (funnel) | `mql_id` | → closed_deals |
| closed_deals (funnel) | `mql_id` (`seller_id` also unique) | `seller_id` → sellers (only 380 of 842 match, so use LEFT JOIN) |

## Known traps — check every query against these
1. **Use `customer_unique_id` for anything about people** (retention, repeat rate).
   `customer_id` is new for every order.
2. **Fan-out:** joining order_items or order_payments to orders multiplies rows.
   Aggregate to order level FIRST, then join. Never SUM payment_value after
   joining items.
3. **Reviews** can have duplicates per order — dedupe (latest review per order).
4. **Geolocation** has many rows per zip — use AVG(lat/lng) per prefix before joining.
5. **Delivery metrics** only for `order_status = 'delivered'` with non-null dates.
6. **Time window:** data is sparse at the edges. Default window
   2017-01-01 to 2018-08-31 unless stated otherwise; say so in the report.
7. Product column names contain source typos (`product_name_lenght`) — keep as is.
8. Prefer `COUNT(DISTINCT ...)` whenever counting entities after a join.
9. **Orders without items:** 775 orders (mostly unavailable/canceled) have no
   order_items rows but carry R$162.6k of payments. An inner join orders → items
   drops them: use LEFT JOIN, or sum payments from order_payments directly.
10. **Funnel → sellers coverage:** 462 of 842 won sellers are missing from
   `sellers` (about half of each month's wins, and every win from Sep 2018 on). LEFT JOIN, and
   caveat any "won sellers who sold" metric.
11. **Split baskets:** a second order within 24 h of the first is usually the same basket split
   into several orders (896 of 2,888 "second orders", 269 in the same second). A "return" needs
   a purchase >= 24 h after the first; otherwise 180-day repeat reads 2.82% instead of 1.97%.
12. **Late = calendar day:** `order_estimated_delivery_date` is a date stored as midnight. Compare
   `::DATE` values; comparing timestamps marks 1,291 on-the-day deliveries late (7,822 vs 6,531).
13. **Reviews before delivery:** 74.5% of late orders (0.2% of on-time) are reviewed before they
   arrive. Any rating-vs-delivery analysis needs a sensitivity check on `review_creation_date`.
14. **Follow-up end:** daily orders collapse after 2018-08-22 (~250/day, then 144, 99 … 1). Use
   2018-08-23 (exclusive) as the end of observation for retention and repeat-purchase windows.

## SQL style
- CTEs over nested subqueries; one CTE per logical step, named clearly
- Comment the grain at the top of each query: `-- grain: one row per seller per month`
- Before trusting a result, run a sanity check: row counts before/after joins,
  totals reconcile with a simple direct count

## Statistics rules
- State H0, H1, the test, alpha (default 0.05) BEFORE looking at results
- Proportions → two-proportion z-test or chi-square; means → Welch t-test;
  skewed values (spend, delays) → Mann-Whitney or bootstrap CI
- Always report effect size + 95% CI, not only the p-value
- Check sample size per group; flag groups with n < 30
- Correlation ≠ causation: name likely confounders (region, category, price)
- If not significant, say clearly "no evidence of a difference" — never
  "trend toward"
- Multiple comparisons across many categories/regions → note the risk, apply
  Bonferroni or Benjamini-Hochberg

## A/B test dataset (marketing_AB.csv)
Columns: user id, test group (ad / psa), converted, total ads, most ads day,
most ads hour. Groups are highly unbalanced — report n per group and use
methods that handle it. Check for sample ratio mismatch before reading results.

## Workflow for every analysis
1. **Explore** — restate the business question; inspect only the tables needed
2. **Plan** — list queries and tests in a todo list; wait for human approval
3. **Execute** — one step at a time; save SQL; show intermediate numbers
4. **Verify** — run sanity checks + the trap list above; report anything odd
5. **Recommend** — write the report

Do not write conclusions until all planned queries have run.

## Report format (reports/*.md) — max one page
1. **Decision** — one sentence recommendation
2. **Key finding** — the number that drives it, with CI / significance
3. **Evidence** — 2–3 bullets, one chart max
4. **Caveats** — data limits, confounders
5. **Next step** — what to test or measure next

Write for a busy founder: lead with the answer, no jargon, no filler.

## Guardrails
- Never modify `data/` or raw files
- Never invent numbers — every figure must come from a saved query
- If a question is ambiguous, ask before running anything heavy
