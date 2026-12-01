-- 03_late_delivery_reviews.sql
-- Purpose: A2. Do late deliveries lower review scores?
-- Engine: DuckDB, data/olist.duckdb opened READ-ONLY. Every statement is a SELECT.
--
-- Definitions (fixed before any review score was compared):
--   eligible  = order_status 'delivered' with a customer delivery date (trap 5),
--               purchased 2017-01-01 .. 2018-08-31 (trap 6)
--   late      = delivered on a LATER CALENDAR DAY than the estimated date. The estimate is a
--               date stored as midnight, so comparing timestamps would flag an order delivered at
--               15:00 on the promised day as late (agent_sql_log.md, entry 3)
--   review    = latest review per order: answer timestamp, then review_id (trap 3)
--   covariates are aggregated to ORDER level before joining (trap 2): order value = sum of item
--   prices, category = category of the most expensive item (ties broken by order_item_id)

-- check: 3.1 order_level
-- grain: one row per eligible delivered order that has a review
WITH delivered AS (
    SELECT o.order_id, o.customer_id, o.order_purchase_timestamp,
           o.order_delivered_customer_date, o.order_estimated_delivery_date,
           date_diff('day', o.order_estimated_delivery_date::DATE,
                            o.order_delivered_customer_date::DATE)          AS days_late,
           date_diff('day', o.order_purchase_timestamp::DATE,
                            o.order_delivered_customer_date::DATE)          AS days_to_deliver
    FROM orders o
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_purchase_timestamp >= TIMESTAMP '2017-01-01'
      AND o.order_purchase_timestamp <  TIMESTAMP '2018-09-01'
),
latest_review AS (      -- grain: one row per order
    SELECT order_id, review_score, review_creation_date
    FROM (
        SELECT r.*, ROW_NUMBER() OVER (PARTITION BY order_id
                    ORDER BY review_answer_timestamp DESC, review_id DESC) AS rn
        FROM order_reviews r
    ) WHERE rn = 1
),
item_totals AS (        -- grain: one row per order
    SELECT order_id, SUM(price) AS order_value, SUM(freight_value) AS freight_value,
           COUNT(*) AS n_items, COUNT(DISTINCT seller_id) AS n_sellers
    FROM order_items GROUP BY order_id
),
main_item AS (          -- grain: one row per order (most expensive item)
    SELECT order_id, product_id
    FROM (
        SELECT order_id, product_id, ROW_NUMBER() OVER (PARTITION BY order_id
                    ORDER BY price DESC, order_item_id) AS rn
        FROM order_items
    ) WHERE rn = 1
)
SELECT d.order_id,
       date_trunc('month', d.order_purchase_timestamp)::DATE        AS purchase_month,
       cu.customer_state,
       COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category,
       it.order_value, it.freight_value, it.n_items, it.n_sellers,
       d.days_late, d.days_to_deliver,
       (d.days_late > 0)::INT                                        AS late,
       lr.review_score,
       (lr.review_score <= 2)::INT                                   AS low_score,
       (lr.review_creation_date::DATE < d.order_delivered_customer_date::DATE)::INT
                                                                     AS reviewed_before_delivery
FROM delivered d
JOIN latest_review lr       ON lr.order_id = d.order_id
JOIN customers cu           ON cu.customer_id = d.customer_id
LEFT JOIN item_totals it    ON it.order_id = d.order_id
LEFT JOIN main_item mi      ON mi.order_id = d.order_id
LEFT JOIN products p        ON p.product_id = mi.product_id
LEFT JOIN category_translation t ON t.product_category_name = p.product_category_name;

-- check: 3.2 late_flag_comparison
-- grain: one row. How many orders the naive timestamp comparison would call late
SELECT COUNT(*) AS n_eligible,
       COUNT(*) FILTER (WHERE order_delivered_customer_date > order_estimated_delivery_date)   AS late_by_timestamp,
       COUNT(*) FILTER (WHERE order_delivered_customer_date::DATE > order_estimated_delivery_date::DATE) AS late_by_date
FROM orders
WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
  AND order_purchase_timestamp >= TIMESTAMP '2017-01-01'
  AND order_purchase_timestamp <  TIMESTAMP '2018-09-01';
