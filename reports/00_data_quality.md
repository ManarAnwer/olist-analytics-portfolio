# 00 — Data quality: schema and known traps

*Source: `sql/01_schema_checks.sql` (check names in brackets). Full output: `reports/00_data_quality_query_output.txt`. Database rebuilt 2026-11-29 from the 9 Olist CSVs, the 2 Marketing Funnel CSVs and marketing_AB.csv, opened read-only.*

## Decision
The schema in CLAUDE.md holds, with **two corrections**: `review_id` is not a unique key, and an inner join from orders to order_items drops 775 orders and R$162.6k of payments. Every trap except #6 (whose effect is small) changes results if ignored, so all 8 stay on the checklist.

## Keys and relationships
| Table | Rows | Grain | PK unique? | Key nulls |
|---|---|---|---|---|
| orders | 99,441 | 1 per order | yes | 0 |
| customers | 99,441 | 1 per order-customer | yes | 0 |
| order_items | 112,650 | 1 per (order, item) | yes | 0 |
| order_payments | 103,886 | 1 per (order, payment_sequential) | yes | 0 |
| order_reviews | 99,224 | 1 per (review_id, order_id) | **review_id: no (814 dupes)** | 0 |
| products | 32,951 | 1 per product | yes | category null in 610 (1.85%) |
| sellers | 3,095 | 1 per seller | yes | 0 |
| geolocation | 1,000,163 | many per zip (19,015 zips) | n/a | 0 |
| category_translation | 71 | 1 per category | yes | 0 |

- **No orphans** on any order, product or seller FK [2.1]. Each customer_id has exactly 1 order [2.4].
- **Gaps:** 2 categories have no English name (13 products) [2.2]. 278 customers and 7 sellers have a zip prefix that isn't in geolocation [2.1]. 775 orders have no items, mostly `unavailable` (603) and `canceled` (164) [2.3b]. 1 order has no payment and 768 have no review [2.3].

## Known traps: do they occur?
| # | Trap | Occurs? | Proof |
|---|---|---|---|
| 1 | customer_id ≠ person | **Yes** | Repeat buyers: 0 by customer_id, **2,997 (3.12%)** by customer_unique_id. 99,441 ids map to 96,096 people [3.1] |
| 2 | Fan-out on join | **Yes** | Joining items and then payments turns 99,441 orders into 117,601 rows. SUM(payment_value) becomes R$20.31M instead of R$16.01M (**+26.9%**) [3.2] |
| 3 | Duplicate reviews | **Yes** | 547 orders have 2–3 reviews, and 202 of them have conflicting scores. 789 review_ids are attached to more than one order. Deduping moves the mean score only from 4.0864 to 4.0863 [3.3, 3.3b] |
| 4 | Geolocation many rows per zip | **Yes** | Median 29 rows per zip, max 1,146. A naive join turns 99,441 customers into **15.08M rows**. Also 261,831 rows are exact duplicates and 42 are outside Brazil [3.4, 3.4b] |
| 5 | Delivery metrics need delivered + dates | **Yes** | 96,470 orders (97.0%) are eligible. 8 delivered orders have no delivery date, and 6 canceled orders do have one. 166 orders reached the carrier before purchase and 23 reached the customer before the carrier [3.5–3.5c] |
| 6 | Sparse edges | **Yes, small** | Sep–Dec 2016 has 329 orders and Sep–Oct 2018 has 20. Nov 2016 has none. The default window keeps 99.65% [3.6, 3.6b] |
| 7 | Typo column names | **Yes** | `product_name_lenght`, `product_description_lenght` [3.7] |
| 8 | Need COUNT(DISTINCT) after join | **Yes** | The same join gives COUNT(*) = 117,601 against 98,665 distinct orders, a 1.19× overcount [3.8] |

## Marketing funnel (mql → closed_deals → sellers)
- **Keys hold:** `mql_id` is unique in both tables (8,000 MQLs, 842 deals), each deal's seller is unique, and every deal matches an MQL [4.1–4.3].
- **New trap: 462 of 842 won sellers (54.9%) are missing from `sellers`** [4.3]. About half of each month's wins are missing from Jan to May 2018, and every win from Sep 2018 on is missing (orders data ends 2018-10-17) [4.5, 4.9]. Use a LEFT JOIN, and say "45% of won sellers made a sale" (380 of 842) only with that caveat [4.4].
- Conversion MQL → deal is **10.53%**. MQL volume roughly triples from Jan 2018, so compare periods with care [4.6].
- The profile columns are mostly empty: has_company, has_gtin, average_stock and catalog_size are each over 91% null, and 94.7% of declared_monthly_revenue values are 0 [4.7]. 60 MQLs have a null origin and 1,099 are "unknown" [4.8]. 1 deal was won before its first contact [4.5].

## A/B test table (ab_test, separate Kaggle dataset)
- **Clean:** 588,101 rows, one per user (no duplicate user_ids), no nulls in any column, and no user in both groups [5.1, 5.2]. Values are in range: total_ads 1–2,065 (median 13), hours 0–23, 7 weekdays [5.4].
- **Unbalanced by design:** ad 564,577 (96.0%), psa 23,524 (4.0%). Against a 96/4 split the gap is 0.04 users (chi² ≈ 0), so there is **no sample ratio mismatch** [5.3, 5.6]. The 96/4 target is inferred from the data; the dataset only says "a small portion" saw the PSA.
- **Exposure is balanced:** mean ads 24.82 vs 24.76, median 13 vs 12 [5.5]. This is consistent with random assignment.
- Conversion by group is **not** computed here. Per CLAUDE.md, H0, the test and alpha are stated first, in the A/B analysis.

## Caveats
- The aggregate-then-join method reconciles exactly: R$16,008,872.12 direct = R$15,846,280.17 joined + R$162,591.95 on orders without items [3.2, 2.3c]. Payments must therefore be summed from order_payments directly, not through items.
- The timestamp anomalies in #5 are small (under 0.2%). They are flagged, not removed. A later analysis should decide whether to exclude them.
- "Latest review" ties are broken by answer timestamp and then review_id.

## Next step
CLAUDE.md updated 2026-11-29 with the reviews key, the orders-without-items trap (#9) and the funnel seller-coverage trap (#10). Next analysis: the A/B test (plan first: H0/H1, two-proportion z-test, alpha 0.05, CI and lift).
