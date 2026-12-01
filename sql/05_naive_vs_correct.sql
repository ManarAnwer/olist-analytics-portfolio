-- 05_naive_vs_correct.sql
-- Purpose: evidence for reports/agent_sql_log.md. Each check runs the naive query an agent
-- would plausibly write next to the corrected one, so the size of each mistake is measured.
-- Engine: DuckDB, data/olist.duckdb opened READ-ONLY. Every statement is a SELECT.

-- check: 5.1 repeat_by_customer_id
-- grain: one row. Naive: a "person" is customer_id. Correct: customer_unique_id (trap 1)
WITH p AS (
    SELECT o.customer_id, c.customer_unique_id, o.order_id
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
)
SELECT
    (SELECT COUNT(*) FROM (SELECT customer_id FROM p GROUP BY 1 HAVING COUNT(DISTINCT order_id) > 1))        AS repeaters_naive,
    (SELECT COUNT(DISTINCT customer_id) FROM p)                                                            AS people_naive,
    (SELECT COUNT(*) FROM (SELECT customer_unique_id FROM p GROUP BY 1 HAVING COUNT(DISTINCT order_id) > 1)) AS repeaters_correct,
    (SELECT COUNT(DISTINCT customer_unique_id) FROM p)                                                     AS people_correct;

-- check: 5.2 split_baskets
-- grain: one row per gap bucket between a person's 1st and 2nd purchase
WITH p AS (
    SELECT c.customer_unique_id AS u, o.order_purchase_timestamp AS ts,
           ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id
                              ORDER BY o.order_purchase_timestamp, o.order_id) AS rn
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
gaps AS (
    SELECT a.u, b.ts - a.ts AS gap
    FROM p a JOIN p b ON a.u = b.u AND a.rn = 1 AND b.rn = 2
)
SELECT CASE WHEN gap = INTERVAL 0 SECOND  THEN '1. same second'
            WHEN gap < INTERVAL 1 HOUR    THEN '2. under 1 hour'
            WHEN gap < INTERVAL 24 HOUR   THEN '3. 1 to 24 hours'
            ELSE '4. 24 hours or more' END AS gap_bucket,
       COUNT(*) AS n_people
FROM gaps GROUP BY 1 ORDER BY 1;

-- check: 5.3 review_mean_after_items_join
-- grain: one row. Naive: join reviews to order_items and average, so a 5-item order counts 5
-- times. Correct: one latest review per order (traps 2 and 3)
WITH latest AS (
    SELECT order_id, review_score FROM (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id
                  ORDER BY review_answer_timestamp DESC, review_id DESC) AS rn
        FROM order_reviews) WHERE rn = 1
)
SELECT
    (SELECT COUNT(*) FROM order_reviews r JOIN order_items i ON i.order_id = r.order_id)            AS rows_naive,
    (SELECT AVG(r.review_score) FROM order_reviews r JOIN order_items i ON i.order_id = r.order_id) AS mean_naive,
    (SELECT COUNT(*) FROM latest)                                                                  AS rows_correct,
    (SELECT AVG(review_score) FROM latest)                                                         AS mean_correct,
    (SELECT AVG(review_score) FROM latest WHERE order_id IN
        (SELECT order_id FROM order_items GROUP BY 1 HAVING COUNT(*) = 1))                         AS mean_single_item,
    (SELECT AVG(review_score) FROM latest WHERE order_id IN
        (SELECT order_id FROM order_items GROUP BY 1 HAVING COUNT(*) > 1))                         AS mean_multi_item;

-- check: 5.4 daily_orders_at_end
-- grain: one row per purchase day from 2018-08-15. Shows why follow-up stops at 2018-08-23
SELECT order_purchase_timestamp::DATE AS day, COUNT(*) AS n_orders
FROM orders WHERE order_purchase_timestamp >= TIMESTAMP '2018-08-15'
GROUP BY 1 ORDER BY 1;
