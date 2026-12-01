-- 01_schema_checks.sql
-- Purpose: verify the keys, relationships and "Known traps" described in CLAUDE.md
-- Engine: DuckDB, data/olist.duckdb opened READ-ONLY. Every statement is a SELECT.
-- Run: duckdb -readonly data/olist.duckdb < sql/01_schema_checks.sql
-- Each check starts with a "-- check:" line naming it; the report cites these names.
-- Section 4 (funnel: mql, closed_deals) and Section 5 (ab_test) added 2026-11-29.


-- =====================================================================
-- SECTION 1. Per-table profile: row count, PK uniqueness, key null rates
-- =====================================================================

-- check: 1.1 pk_uniqueness
-- grain: one row per table. pk_dupes = rows - distinct PK values (0 means the PK is unique)
SELECT 'orders' AS tbl, COUNT(*) AS n_rows, COUNT(DISTINCT order_id) AS n_distinct_pk,
       COUNT(*) - COUNT(DISTINCT order_id) AS pk_dupes FROM orders
UNION ALL SELECT 'customers', COUNT(*), COUNT(DISTINCT customer_id),
       COUNT(*) - COUNT(DISTINCT customer_id) FROM customers
UNION ALL SELECT 'order_items (order_id, order_item_id)', COUNT(*),
       COUNT(DISTINCT (order_id, order_item_id)),
       COUNT(*) - COUNT(DISTINCT (order_id, order_item_id)) FROM order_items
UNION ALL SELECT 'order_payments (order_id, payment_sequential)', COUNT(*),
       COUNT(DISTINCT (order_id, payment_sequential)),
       COUNT(*) - COUNT(DISTINCT (order_id, payment_sequential)) FROM order_payments
UNION ALL SELECT 'order_reviews (review_id)', COUNT(*), COUNT(DISTINCT review_id),
       COUNT(*) - COUNT(DISTINCT review_id) FROM order_reviews
UNION ALL SELECT 'order_reviews (review_id, order_id)', COUNT(*),
       COUNT(DISTINCT (review_id, order_id)),
       COUNT(*) - COUNT(DISTINCT (review_id, order_id)) FROM order_reviews
UNION ALL SELECT 'products', COUNT(*), COUNT(DISTINCT product_id),
       COUNT(*) - COUNT(DISTINCT product_id) FROM products
UNION ALL SELECT 'sellers', COUNT(*), COUNT(DISTINCT seller_id),
       COUNT(*) - COUNT(DISTINCT seller_id) FROM sellers
UNION ALL SELECT 'geolocation (zip prefix)', COUNT(*), COUNT(DISTINCT geolocation_zip_code_prefix),
       COUNT(*) - COUNT(DISTINCT geolocation_zip_code_prefix) FROM geolocation
UNION ALL SELECT 'category_translation', COUNT(*), COUNT(DISTINCT product_category_name),
       COUNT(*) - COUNT(DISTINCT product_category_name) FROM category_translation;

-- check: 1.2 key_null_rates
-- grain: one row per (table, key column). pct_null = share of rows where the key is NULL
WITH nulls AS (
    SELECT 'orders' AS tbl, 'order_id' AS col, COUNT(*) AS n, COUNT(*) - COUNT(order_id) AS n_null FROM orders
    UNION ALL SELECT 'orders', 'customer_id', COUNT(*), COUNT(*) - COUNT(customer_id) FROM orders
    UNION ALL SELECT 'orders', 'order_status', COUNT(*), COUNT(*) - COUNT(order_status) FROM orders
    UNION ALL SELECT 'orders', 'order_purchase_timestamp', COUNT(*), COUNT(*) - COUNT(order_purchase_timestamp) FROM orders
    UNION ALL SELECT 'customers', 'customer_id', COUNT(*), COUNT(*) - COUNT(customer_id) FROM customers
    UNION ALL SELECT 'customers', 'customer_unique_id', COUNT(*), COUNT(*) - COUNT(customer_unique_id) FROM customers
    UNION ALL SELECT 'customers', 'customer_zip_code_prefix', COUNT(*), COUNT(*) - COUNT(customer_zip_code_prefix) FROM customers
    UNION ALL SELECT 'order_items', 'order_id', COUNT(*), COUNT(*) - COUNT(order_id) FROM order_items
    UNION ALL SELECT 'order_items', 'order_item_id', COUNT(*), COUNT(*) - COUNT(order_item_id) FROM order_items
    UNION ALL SELECT 'order_items', 'product_id', COUNT(*), COUNT(*) - COUNT(product_id) FROM order_items
    UNION ALL SELECT 'order_items', 'seller_id', COUNT(*), COUNT(*) - COUNT(seller_id) FROM order_items
    UNION ALL SELECT 'order_payments', 'order_id', COUNT(*), COUNT(*) - COUNT(order_id) FROM order_payments
    UNION ALL SELECT 'order_payments', 'payment_sequential', COUNT(*), COUNT(*) - COUNT(payment_sequential) FROM order_payments
    UNION ALL SELECT 'order_reviews', 'review_id', COUNT(*), COUNT(*) - COUNT(review_id) FROM order_reviews
    UNION ALL SELECT 'order_reviews', 'order_id', COUNT(*), COUNT(*) - COUNT(order_id) FROM order_reviews
    UNION ALL SELECT 'order_reviews', 'review_score', COUNT(*), COUNT(*) - COUNT(review_score) FROM order_reviews
    UNION ALL SELECT 'products', 'product_id', COUNT(*), COUNT(*) - COUNT(product_id) FROM products
    UNION ALL SELECT 'products', 'product_category_name', COUNT(*), COUNT(*) - COUNT(product_category_name) FROM products
    UNION ALL SELECT 'sellers', 'seller_id', COUNT(*), COUNT(*) - COUNT(seller_id) FROM sellers
    UNION ALL SELECT 'sellers', 'seller_zip_code_prefix', COUNT(*), COUNT(*) - COUNT(seller_zip_code_prefix) FROM sellers
    UNION ALL SELECT 'geolocation', 'geolocation_zip_code_prefix', COUNT(*), COUNT(*) - COUNT(geolocation_zip_code_prefix) FROM geolocation
    UNION ALL SELECT 'category_translation', 'product_category_name', COUNT(*), COUNT(*) - COUNT(product_category_name) FROM category_translation
)
SELECT tbl, col, n, n_null, ROUND(100.0 * n_null / n, 2) AS pct_null
FROM nulls
ORDER BY n_null DESC, tbl, col;


-- =====================================================================
-- SECTION 2. Relationships: orphans and cardinality
-- =====================================================================

-- check: 2.1 fk_orphans
-- grain: one row per FK. orphans = child rows whose key has no match in the parent table
SELECT 'orders.customer_id -> customers' AS fk,
       COUNT(*) FILTER (WHERE c.customer_id IS NULL) AS orphans, COUNT(*) AS child_rows
FROM orders o LEFT JOIN customers c USING (customer_id)
UNION ALL
SELECT 'order_items.order_id -> orders', COUNT(*) FILTER (WHERE o.order_id IS NULL), COUNT(*)
FROM order_items i LEFT JOIN orders o USING (order_id)
UNION ALL
SELECT 'order_items.product_id -> products', COUNT(*) FILTER (WHERE p.product_id IS NULL), COUNT(*)
FROM order_items i LEFT JOIN products p USING (product_id)
UNION ALL
SELECT 'order_items.seller_id -> sellers', COUNT(*) FILTER (WHERE s.seller_id IS NULL), COUNT(*)
FROM order_items i LEFT JOIN sellers s USING (seller_id)
UNION ALL
SELECT 'order_payments.order_id -> orders', COUNT(*) FILTER (WHERE o.order_id IS NULL), COUNT(*)
FROM order_payments p LEFT JOIN orders o USING (order_id)
UNION ALL
SELECT 'order_reviews.order_id -> orders', COUNT(*) FILTER (WHERE o.order_id IS NULL), COUNT(*)
FROM order_reviews r LEFT JOIN orders o USING (order_id)
UNION ALL
SELECT 'products.category (non-null) -> category_translation',
       COUNT(*) FILTER (WHERE t.product_category_name IS NULL), COUNT(*)
FROM products p LEFT JOIN category_translation t USING (product_category_name)
WHERE p.product_category_name IS NOT NULL
UNION ALL
SELECT 'customers.zip -> geolocation', COUNT(*) FILTER (WHERE g.zip IS NULL), COUNT(*)
FROM customers c
LEFT JOIN (SELECT DISTINCT geolocation_zip_code_prefix AS zip FROM geolocation) g
       ON c.customer_zip_code_prefix = g.zip
UNION ALL
SELECT 'sellers.zip -> geolocation', COUNT(*) FILTER (WHERE g.zip IS NULL), COUNT(*)
FROM sellers s
LEFT JOIN (SELECT DISTINCT geolocation_zip_code_prefix AS zip FROM geolocation) g
       ON s.seller_zip_code_prefix = g.zip;

-- check: 2.2 categories_missing_translation
-- grain: one row per product category that has no English name
SELECT p.product_category_name, COUNT(*) AS n_products
FROM products p
LEFT JOIN category_translation t USING (product_category_name)
WHERE p.product_category_name IS NOT NULL AND t.product_category_name IS NULL
GROUP BY 1 ORDER BY 2 DESC;

-- check: 2.3 parent_coverage
-- grain: one row per parent table. How many parents have at least one child row
SELECT 'orders with >=1 item' AS what, COUNT(*) FILTER (WHERE i.order_id IS NOT NULL) AS n, COUNT(*) AS of_total
FROM orders o LEFT JOIN (SELECT DISTINCT order_id FROM order_items) i USING (order_id)
UNION ALL
SELECT 'orders with >=1 payment', COUNT(*) FILTER (WHERE p.order_id IS NOT NULL), COUNT(*)
FROM orders o LEFT JOIN (SELECT DISTINCT order_id FROM order_payments) p USING (order_id)
UNION ALL
SELECT 'orders with >=1 review', COUNT(*) FILTER (WHERE r.order_id IS NOT NULL), COUNT(*)
FROM orders o LEFT JOIN (SELECT DISTINCT order_id FROM order_reviews) r USING (order_id)
UNION ALL
SELECT 'customers with >=1 order', COUNT(*) FILTER (WHERE o.customer_id IS NOT NULL), COUNT(*)
FROM customers c LEFT JOIN (SELECT DISTINCT customer_id FROM orders) o USING (customer_id)
UNION ALL
SELECT 'sellers with >=1 item', COUNT(*) FILTER (WHERE i.seller_id IS NOT NULL), COUNT(*)
FROM sellers s LEFT JOIN (SELECT DISTINCT seller_id FROM order_items) i USING (seller_id);

-- check: 2.3b orders_without_items_by_status
-- grain: one row per order_status, for orders that have no order_items rows
SELECT o.order_status, COUNT(*) AS n_orders
FROM orders o
LEFT JOIN (SELECT DISTINCT order_id FROM order_items) i USING (order_id)
WHERE i.order_id IS NULL
GROUP BY 1 ORDER BY 2 DESC;

-- check: 2.3c payments_of_orders_without_items
-- grain: one row. Explains why an inner join to items loses payment value
SELECT COUNT(DISTINCT p.order_id) AS orders, ROUND(SUM(p.payment_value), 2) AS payment_value
FROM order_payments p
WHERE p.order_id NOT IN (SELECT order_id FROM order_items);

-- check: 2.4 orders_per_customer_id
-- grain: one row per "number of orders a customer_id has". CLAUDE.md claims always 1
WITH per_cust AS (
    SELECT customer_id, COUNT(*) AS n_orders FROM orders GROUP BY 1
)
SELECT n_orders, COUNT(*) AS n_customer_ids FROM per_cust GROUP BY 1 ORDER BY 1;


-- =====================================================================
-- SECTION 3. Known traps (CLAUDE.md numbering)
-- =====================================================================

-- check: 3.1 trap1_customer_id_vs_unique_id
-- grain: one row. Same question ("how many customers ordered more than once?") asked two ways
WITH orders_by_cust_id AS (
    SELECT o.customer_id, COUNT(DISTINCT o.order_id) AS n_orders
    FROM orders o GROUP BY 1
),
orders_by_person AS (
    SELECT c.customer_unique_id, COUNT(DISTINCT o.order_id) AS n_orders
    FROM orders o JOIN customers c USING (customer_id) GROUP BY 1
)
SELECT
    (SELECT COUNT(*) FROM orders_by_cust_id) AS n_customer_ids,
    (SELECT COUNT(*) FROM orders_by_person) AS n_people,
    (SELECT COUNT(*) FILTER (WHERE n_orders > 1) FROM orders_by_cust_id) AS repeaters_by_customer_id,
    (SELECT COUNT(*) FILTER (WHERE n_orders > 1) FROM orders_by_person) AS repeaters_by_unique_id,
    ROUND(100.0 * (SELECT COUNT(*) FILTER (WHERE n_orders > 1) FROM orders_by_person)
          / (SELECT COUNT(*) FROM orders_by_person), 2) AS repeat_rate_pct_by_unique_id;

-- check: 3.1b customer_ids_per_person
-- grain: one row per "number of customer_ids one person has"
WITH per_person AS (
    SELECT customer_unique_id, COUNT(*) AS n_ids FROM customers GROUP BY 1
)
SELECT n_ids, COUNT(*) AS n_people FROM per_person GROUP BY 1 ORDER BY 1;

-- check: 3.2 trap2_fanout_revenue
-- grain: one row. Payment total done right (direct) vs wrong (after joining items)
WITH direct AS (
    SELECT SUM(payment_value) AS total_payments, COUNT(DISTINCT order_id) AS n_orders
    FROM order_payments
),
naive_join AS (
    -- WRONG on purpose: one order with 2 items and 2 payments becomes 4 rows
    SELECT SUM(p.payment_value) AS total_payments, COUNT(*) AS n_rows,
           COUNT(DISTINCT o.order_id) AS n_orders
    FROM orders o
    JOIN order_items i USING (order_id)
    JOIN order_payments p USING (order_id)
),
order_level AS (
    -- RIGHT: aggregate each child table to one row per order first, then join
    SELECT o.order_id, it.n_items, it.items_value, pay.paid
    FROM orders o
    JOIN (SELECT order_id, COUNT(*) AS n_items, SUM(price + freight_value) AS items_value
          FROM order_items GROUP BY 1) it USING (order_id)
    JOIN (SELECT order_id, SUM(payment_value) AS paid
          FROM order_payments GROUP BY 1) pay USING (order_id)
)
SELECT
    ROUND(d.total_payments, 2) AS payments_direct,
    ROUND(n.total_payments, 2) AS payments_after_naive_join,
    ROUND(100.0 * (n.total_payments / d.total_payments - 1), 2) AS inflation_pct,
    (SELECT COUNT(*) FROM orders) AS orders_rows,
    n.n_rows AS rows_after_naive_join,
    (SELECT COUNT(*) FROM order_level) AS rows_order_level_join,
    ROUND((SELECT SUM(paid) FROM order_level), 2) AS payments_order_level_join
FROM direct d, naive_join n;

-- check: 3.2b fanout_order_shapes
-- grain: one row. How many orders have more than one item / more than one payment row
SELECT
    (SELECT COUNT(*) FROM (SELECT order_id FROM order_items GROUP BY 1 HAVING COUNT(*) > 1)) AS orders_multi_item,
    (SELECT COUNT(*) FROM (SELECT order_id FROM order_payments GROUP BY 1 HAVING COUNT(*) > 1)) AS orders_multi_payment,
    (SELECT MAX(n) FROM (SELECT COUNT(*) AS n FROM order_items GROUP BY order_id)) AS max_items_per_order,
    (SELECT MAX(n) FROM (SELECT COUNT(*) AS n FROM order_payments GROUP BY order_id)) AS max_payments_per_order;

-- check: 3.3 trap3_review_duplicates
-- grain: one row. Duplicates in both directions
SELECT
    (SELECT COUNT(*) FROM order_reviews) AS review_rows,
    (SELECT COUNT(DISTINCT order_id) FROM order_reviews) AS orders_reviewed,
    (SELECT COUNT(*) FROM (SELECT order_id FROM order_reviews GROUP BY 1 HAVING COUNT(*) > 1)) AS orders_with_2plus_reviews,
    (SELECT MAX(n) FROM (SELECT COUNT(*) AS n FROM order_reviews GROUP BY order_id)) AS max_reviews_per_order,
    (SELECT COUNT(*) FROM (SELECT review_id FROM order_reviews GROUP BY 1 HAVING COUNT(DISTINCT order_id) > 1)) AS review_ids_on_2plus_orders;

-- check: 3.3b review_dedupe_effect
-- grain: one row. Does dedupe (latest review per order) change the average score?
WITH latest AS (
    SELECT *
    FROM order_reviews
    QUALIFY ROW_NUMBER() OVER (PARTITION BY order_id
                               ORDER BY review_creation_date DESC, review_answer_timestamp DESC, review_id) = 1
),
dup_orders AS (
    SELECT order_id FROM order_reviews GROUP BY 1 HAVING COUNT(*) > 1
)
SELECT
    (SELECT COUNT(*) FROM latest) AS rows_after_dedupe,
    ROUND((SELECT AVG(review_score) FROM order_reviews), 4) AS avg_score_raw,
    ROUND((SELECT AVG(review_score) FROM latest), 4) AS avg_score_deduped,
    (SELECT COUNT(*) FROM (
        SELECT order_id FROM order_reviews WHERE order_id IN (SELECT order_id FROM dup_orders)
        GROUP BY 1 HAVING COUNT(DISTINCT review_score) > 1)) AS dup_orders_with_conflicting_scores;

-- check: 3.4 trap4_geolocation_multiplicity
-- grain: one row. Rows per zip prefix, and what a naive join does to customers
WITH per_zip AS (
    SELECT geolocation_zip_code_prefix AS zip, COUNT(*) AS n
    FROM geolocation GROUP BY 1
),
naive AS (
    SELECT COUNT(*) AS n_rows FROM customers c
    JOIN geolocation g ON c.customer_zip_code_prefix = g.geolocation_zip_code_prefix
),
agg_join AS (
    SELECT COUNT(*) AS n_rows FROM customers c
    LEFT JOIN (SELECT geolocation_zip_code_prefix AS zip,
                      AVG(geolocation_lat) AS lat, AVG(geolocation_lng) AS lng
               FROM geolocation GROUP BY 1) g
      ON c.customer_zip_code_prefix = g.zip
)
SELECT
    (SELECT COUNT(*) FROM per_zip) AS n_zip_prefixes,
    (SELECT MIN(n) FROM per_zip) AS min_rows_per_zip,
    (SELECT MEDIAN(n) FROM per_zip) AS median_rows_per_zip,
    (SELECT MAX(n) FROM per_zip) AS max_rows_per_zip,
    (SELECT COUNT(*) FROM customers) AS customer_rows,
    (SELECT n_rows FROM naive) AS rows_after_naive_join,
    (SELECT n_rows FROM agg_join) AS rows_after_aggregated_left_join;

-- check: 3.4b geolocation_exact_duplicates_and_bad_coords
-- grain: one row. Fully duplicated rows, and points outside Brazil's bounding box
-- (Brazil roughly lat -34..+6, lng -74..-34)
SELECT
    (SELECT COUNT(*) FROM geolocation) - (SELECT COUNT(*) FROM (SELECT DISTINCT * FROM geolocation)) AS exact_duplicate_rows,
    (SELECT COUNT(*) FROM geolocation
      WHERE geolocation_lat NOT BETWEEN -34 AND 6 OR geolocation_lng NOT BETWEEN -74 AND -34) AS rows_outside_brazil;

-- check: 3.5 trap5_delivery_metric_eligibility
-- grain: one row per order_status, with how many have the dates a delivery metric needs
SELECT order_status,
       COUNT(*) AS n_orders,
       COUNT(order_delivered_customer_date) AS has_delivered_date,
       COUNT(*) FILTER (WHERE order_delivered_customer_date IS NOT NULL
                          AND order_estimated_delivery_date IS NOT NULL) AS has_both_dates
FROM orders
GROUP BY 1 ORDER BY 2 DESC;

-- check: 3.5b delivery_date_anomalies
-- grain: one row. Impossible or suspicious date orderings among all orders
SELECT
    COUNT(*) FILTER (WHERE order_status = 'delivered' AND order_delivered_customer_date IS NULL) AS delivered_missing_customer_date,
    COUNT(*) FILTER (WHERE order_status = 'delivered' AND order_delivered_carrier_date IS NULL) AS delivered_missing_carrier_date,
    COUNT(*) FILTER (WHERE order_status = 'delivered' AND order_approved_at IS NULL) AS delivered_missing_approved,
    COUNT(*) FILTER (WHERE order_status <> 'delivered' AND order_delivered_customer_date IS NOT NULL) AS not_delivered_but_has_date,
    COUNT(*) FILTER (WHERE order_delivered_customer_date < order_purchase_timestamp) AS delivered_before_purchase,
    COUNT(*) FILTER (WHERE order_delivered_carrier_date < order_purchase_timestamp) AS carrier_before_purchase,
    COUNT(*) FILTER (WHERE order_delivered_customer_date < order_delivered_carrier_date) AS customer_before_carrier,
    COUNT(*) FILTER (WHERE order_approved_at < order_purchase_timestamp) AS approved_before_purchase
FROM orders;

-- check: 3.5c clean_delivery_sample
-- grain: one row. Size of the sample a delivery metric should use
SELECT COUNT(*) AS eligible_orders,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM orders), 2) AS pct_of_all_orders
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL;

-- check: 3.6 trap6_orders_per_month
-- grain: one row per purchase month
SELECT DATE_TRUNC('month', order_purchase_timestamp)::DATE AS month,
       COUNT(*) AS n_orders,
       CASE WHEN order_purchase_timestamp >= TIMESTAMP '2017-01-01'
             AND order_purchase_timestamp <  TIMESTAMP '2018-09-01' THEN 'in' ELSE 'OUT' END AS default_window
FROM orders
GROUP BY 1, 3 ORDER BY 1;

-- check: 3.6b window_coverage
-- grain: one row. Share of orders the default window keeps, and the data's date range
SELECT MIN(order_purchase_timestamp) AS first_order,
       MAX(order_purchase_timestamp) AS last_order,
       COUNT(*) FILTER (WHERE order_purchase_timestamp >= TIMESTAMP '2017-01-01'
                          AND order_purchase_timestamp <  TIMESTAMP '2018-09-01') AS in_window,
       COUNT(*) AS total,
       ROUND(100.0 * COUNT(*) FILTER (WHERE order_purchase_timestamp >= TIMESTAMP '2017-01-01'
                          AND order_purchase_timestamp <  TIMESTAMP '2018-09-01') / COUNT(*), 2) AS pct_in_window
FROM orders;

-- check: 3.7 trap7_typo_columns
-- grain: one row per products column whose name contains 'lenght'
SELECT column_name, data_type
FROM information_schema.columns
WHERE table_name = 'products' AND column_name LIKE '%lenght%'
ORDER BY column_name;

-- check: 3.8 trap8_count_distinct_after_join
-- grain: one row. "How many orders/sellers in category X": COUNT(*) vs COUNT(DISTINCT) after a join
WITH joined AS (
    SELECT o.order_id, i.seller_id
    FROM orders o
    JOIN order_items i USING (order_id)
    JOIN order_payments p USING (order_id)
)
SELECT COUNT(*) AS count_star,
       COUNT(DISTINCT order_id) AS distinct_orders,
       COUNT(DISTINCT seller_id) AS distinct_sellers,
       ROUND(1.0 * COUNT(*) / COUNT(DISTINCT order_id), 3) AS overcount_factor
FROM joined;


-- =====================================================================
-- SECTION 4. Marketing funnel (mql -> closed_deals -> sellers). Added 2026-11-29
-- =====================================================================

-- check: 4.1 funnel_pk_and_nulls
-- grain: one row per table. PK uniqueness and key nulls
SELECT 'mql' AS tbl, COUNT(*) AS n_rows, COUNT(DISTINCT mql_id) AS n_distinct_pk,
       COUNT(*) - COUNT(DISTINCT mql_id) AS pk_dupes,
       COUNT(*) - COUNT(mql_id) AS null_mql_id,
       NULL::BIGINT AS null_seller_id,
       COUNT(*) - COUNT(first_contact_date) AS null_date,
       COUNT(*) - COUNT(origin) AS null_origin
FROM mql
UNION ALL
SELECT 'closed_deals', COUNT(*), COUNT(DISTINCT mql_id), COUNT(*) - COUNT(DISTINCT mql_id),
       COUNT(*) - COUNT(mql_id), COUNT(*) - COUNT(seller_id),
       COUNT(*) - COUNT(won_date), NULL
FROM closed_deals;

-- check: 4.2 funnel_seller_id_unique_in_deals
-- grain: one row. Is each seller won only once?
SELECT COUNT(*) AS deal_rows, COUNT(DISTINCT seller_id) AS distinct_sellers,
       COUNT(*) - COUNT(DISTINCT seller_id) AS seller_dupes
FROM closed_deals;

-- check: 4.3 funnel_fk_orphans
-- grain: one row per FK
SELECT 'closed_deals.mql_id -> mql' AS fk,
       COUNT(*) FILTER (WHERE m.mql_id IS NULL) AS orphans, COUNT(*) AS child_rows
FROM closed_deals d LEFT JOIN mql m USING (mql_id)
UNION ALL
SELECT 'closed_deals.seller_id -> sellers',
       COUNT(*) FILTER (WHERE s.seller_id IS NULL), COUNT(*)
FROM closed_deals d LEFT JOIN sellers s USING (seller_id);

-- check: 4.4 funnel_conversion_and_sales_activity
-- grain: one row. MQL -> deal conversion, and how many won sellers ever sold anything
WITH won_sellers AS (
    SELECT DISTINCT seller_id FROM closed_deals
),
active AS (
    SELECT DISTINCT seller_id FROM order_items
)
SELECT
    (SELECT COUNT(*) FROM mql) AS mqls,
    (SELECT COUNT(DISTINCT mql_id) FROM closed_deals) AS deals,
    ROUND(100.0 * (SELECT COUNT(DISTINCT mql_id) FROM closed_deals) / (SELECT COUNT(*) FROM mql), 2) AS conversion_pct,
    (SELECT COUNT(*) FROM won_sellers) AS won_sellers,
    (SELECT COUNT(*) FROM won_sellers w JOIN active a USING (seller_id)) AS won_sellers_with_sales,
    ROUND(100.0 * (SELECT COUNT(*) FROM won_sellers w JOIN active a USING (seller_id))
          / (SELECT COUNT(*) FROM won_sellers), 2) AS pct_with_sales;

-- check: 4.5 funnel_dates
-- grain: one row. Date ranges, and deals won before first contact (impossible)
SELECT
    (SELECT MIN(first_contact_date) FROM mql) AS first_mql,
    (SELECT MAX(first_contact_date) FROM mql) AS last_mql,
    (SELECT MIN(won_date) FROM closed_deals) AS first_won,
    (SELECT MAX(won_date) FROM closed_deals) AS last_won,
    (SELECT MAX(order_purchase_timestamp) FROM orders) AS last_order,
    (SELECT COUNT(*) FROM closed_deals d JOIN mql m USING (mql_id)
      WHERE d.won_date < m.first_contact_date) AS won_before_first_contact;

-- check: 4.6 funnel_mql_per_month
-- grain: one row per first-contact month
SELECT DATE_TRUNC('month', m.first_contact_date)::DATE AS month,
       COUNT(*) AS mqls,
       COUNT(d.mql_id) AS deals_from_these_mqls
FROM mql m LEFT JOIN closed_deals d USING (mql_id)
GROUP BY 1 ORDER BY 1;

-- check: 4.7 funnel_closed_deals_null_rates
-- grain: one row per closed_deals column. Sparse profile columns
UNPIVOT (
    SELECT
        ROUND(100.0 * (COUNT(*) - COUNT(business_segment)) / COUNT(*), 1) AS business_segment,
        ROUND(100.0 * (COUNT(*) - COUNT(lead_type)) / COUNT(*), 1) AS lead_type,
        ROUND(100.0 * (COUNT(*) - COUNT(lead_behaviour_profile)) / COUNT(*), 1) AS lead_behaviour_profile,
        ROUND(100.0 * (COUNT(*) - COUNT(has_company)) / COUNT(*), 1) AS has_company,
        ROUND(100.0 * (COUNT(*) - COUNT(has_gtin)) / COUNT(*), 1) AS has_gtin,
        ROUND(100.0 * (COUNT(*) - COUNT(average_stock)) / COUNT(*), 1) AS average_stock,
        ROUND(100.0 * (COUNT(*) - COUNT(business_type)) / COUNT(*), 1) AS business_type,
        ROUND(100.0 * (COUNT(*) - COUNT(declared_product_catalog_size)) / COUNT(*), 1) AS declared_product_catalog_size,
        ROUND(100.0 * (COUNT(*) - COUNT(declared_monthly_revenue)) / COUNT(*), 1) AS declared_monthly_revenue,
        ROUND(100.0 * COUNT(*) FILTER (WHERE declared_monthly_revenue = 0) / COUNT(*), 1) AS declared_monthly_revenue_is_zero
    FROM closed_deals
) ON COLUMNS(*) INTO NAME col VALUE pct_null
ORDER BY pct_null DESC;

-- check: 4.8 funnel_origin_nulls
-- grain: one row per mql origin
SELECT COALESCE(origin, '(null)') AS origin, COUNT(*) AS mqls
FROM mql GROUP BY 1 ORDER BY 2 DESC;

-- check: 4.9 funnel_unmatched_sellers_by_won_month
-- grain: one row per won month. Are the won sellers missing from `sellers` just recent wins?
SELECT DATE_TRUNC('month', d.won_date)::DATE AS won_month,
       COUNT(*) AS deals,
       COUNT(s.seller_id) AS in_sellers_table,
       COUNT(*) - COUNT(s.seller_id) AS not_in_sellers_table
FROM closed_deals d LEFT JOIN sellers s USING (seller_id)
GROUP BY 1 ORDER BY 1;


-- =====================================================================
-- SECTION 5. A/B test table (ab_test, from marketing_AB.csv). Added 2026-11-29
-- Data checks only. Conversion by group is deliberately NOT computed here:
-- per CLAUDE.md, H0/H1/test/alpha are stated first, in the A/B analysis.
-- =====================================================================

-- check: 5.1 ab_pk_and_nulls
-- grain: one row. user_id uniqueness and nulls on every column
SELECT COUNT(*) AS n_rows,
       COUNT(DISTINCT user_id) AS distinct_users,
       COUNT(*) - COUNT(DISTINCT user_id) AS user_id_dupes,
       COUNT(*) - COUNT(user_id) AS null_user_id,
       COUNT(*) - COUNT(test_group) AS null_test_group,
       COUNT(*) - COUNT(converted) AS null_converted,
       COUNT(*) - COUNT(total_ads) AS null_total_ads,
       COUNT(*) - COUNT(most_ads_day) AS null_most_ads_day,
       COUNT(*) - COUNT(most_ads_hour) AS null_most_ads_hour
FROM ab_test;

-- check: 5.2 ab_users_in_both_groups
-- grain: one row. Users assigned to more than one group (contamination)
SELECT COUNT(*) AS users_in_2plus_groups
FROM (SELECT user_id FROM ab_test GROUP BY 1 HAVING COUNT(DISTINCT test_group) > 1);

-- check: 5.3 ab_group_sizes
-- grain: one row per test_group. Allocation, for the sample-ratio check
SELECT test_group, COUNT(*) AS n_users,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_users
FROM ab_test GROUP BY 1 ORDER BY 2 DESC;

-- check: 5.4 ab_value_domains
-- grain: one row. Ranges and allowed values
SELECT MIN(total_ads) AS min_total_ads,
       MEDIAN(total_ads) AS median_total_ads,
       MAX(total_ads) AS max_total_ads,
       COUNT(*) FILTER (WHERE total_ads <= 0) AS total_ads_zero_or_less,
       MIN(most_ads_hour) AS min_hour, MAX(most_ads_hour) AS max_hour,
       COUNT(DISTINCT most_ads_day) AS n_days,
       STRING_AGG(DISTINCT most_ads_day, ', ' ORDER BY most_ads_day) AS days
FROM ab_test;

-- check: 5.5 ab_exposure_balance
-- grain: one row per test_group. Covariate balance: exposure should look alike if assignment was random
SELECT test_group,
       ROUND(AVG(total_ads), 2) AS mean_total_ads,
       MEDIAN(total_ads) AS median_total_ads,
       QUANTILE_CONT(total_ads, 0.9) AS p90_total_ads,
       MODE(most_ads_day) AS modal_day,
       MODE(most_ads_hour) AS modal_hour
FROM ab_test GROUP BY 1 ORDER BY 1;

-- check: 5.6 ab_srm_vs_96_4
-- grain: one row. Sample-ratio-mismatch chi-square against an assumed 96/4 design
-- (the dataset says "most see ads, a small portion see a PSA"; 96/4 is inferred, not documented).
-- 1 df: chi2 > 3.84 would mean p < 0.05 (mismatch)
WITH obs AS (
    SELECT COUNT(*) FILTER (WHERE test_group = 'ad') AS n_ad,
           COUNT(*) FILTER (WHERE test_group = 'psa') AS n_psa,
           COUNT(*) AS n
    FROM ab_test
)
SELECT n_ad, n_psa,
       ROUND(0.96 * n, 2) AS exp_ad, ROUND(0.04 * n, 2) AS exp_psa,
       ROUND(POWER(n_ad - 0.96 * n, 2) / (0.96 * n) + POWER(n_psa - 0.04 * n, 2) / (0.04 * n), 6) AS chi2
FROM obs;
