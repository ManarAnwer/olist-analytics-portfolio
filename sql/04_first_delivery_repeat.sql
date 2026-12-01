-- 04_first_delivery_repeat.sql
-- Purpose: A3 / H3a. Does a late FIRST delivery make a client less likely to buy again?
-- Engine: DuckDB, data/olist.duckdb opened READ-ONLY. Every statement is a SELECT.
--
-- Definitions (fixed before any repeat rate was split by lateness):
--   person, purchase, return (>= 24 h after first purchase), obs_end 2018-08-23: as in 02
--   first order   = earliest purchase per person (ties: order_id)
--   population    = first order is 'delivered' with a delivery date, first purchase in
--                   Jan 2017 .. Aug 2018, AND delivery + 180 days <= obs_end, so every person
--                   has a full 180-day follow-up after receiving the order
--   late          = delivered on a later calendar day than estimated (as in 03)
--   outcome       = a purchase placed after the first order was delivered and within 180 days
--                   of that delivery. The client must have seen the delay before it can matter.

-- check: 4.1 first_order_level
-- grain: one row per person
WITH purchases AS (
    SELECT c.customer_unique_id, o.order_id, o.order_status,
           o.order_purchase_timestamp AS ts,
           o.order_delivered_customer_date, o.order_estimated_delivery_date,
           c.customer_state
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY customer_unique_id ORDER BY ts, order_id) AS rn
    FROM purchases
),
first_order AS (        -- grain: one row per person
    SELECT * FROM ranked WHERE rn = 1
),
eligible AS (
    SELECT * FROM first_order
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
      AND ts >= TIMESTAMP '2017-01-01' AND ts < TIMESTAMP '2018-09-01'
      AND order_delivered_customer_date + INTERVAL 180 DAY <= TIMESTAMP '2018-08-23'
),
outcome AS (            -- grain: one row per eligible person with a qualifying return
    SELECT DISTINCT e.customer_unique_id
    FROM eligible e
    JOIN purchases p
      ON p.customer_unique_id = e.customer_unique_id
     AND p.ts >= e.ts + INTERVAL 24 HOUR
     AND p.ts >  e.order_delivered_customer_date
     AND p.ts <= e.order_delivered_customer_date + INTERVAL 180 DAY
),
first_value AS (        -- grain: one row per order, aggregated before the join (trap 2)
    SELECT order_id, SUM(price) AS order_value FROM order_items GROUP BY order_id
)
SELECT e.customer_unique_id, e.order_id,
       date_trunc('month', e.ts)::DATE                                     AS purchase_month,
       e.customer_state,
       fv.order_value,
       date_diff('day', e.order_estimated_delivery_date::DATE,
                        e.order_delivered_customer_date::DATE)             AS days_late,
       (e.order_delivered_customer_date::DATE > e.order_estimated_delivery_date::DATE)::INT AS late,
       (o.customer_unique_id IS NOT NULL)::INT                             AS repeat_180d
FROM eligible e
LEFT JOIN outcome o      ON o.customer_unique_id = e.customer_unique_id
LEFT JOIN first_value fv ON fv.order_id = e.order_id;

-- check: 4.2 group_sizes
-- grain: one row per late flag. Outcome-blind: sizes only, used for the power calculation
WITH t AS (
    SELECT c.customer_unique_id, o.order_status, o.order_purchase_timestamp AS ts,
           o.order_delivered_customer_date AS dlv, o.order_estimated_delivery_date AS est,
           ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id
                              ORDER BY o.order_purchase_timestamp, o.order_id) AS rn
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
)
SELECT (dlv::DATE > est::DATE)::INT AS late, COUNT(*) AS n_people
FROM t
WHERE rn = 1 AND order_status = 'delivered' AND dlv IS NOT NULL
  AND ts >= TIMESTAMP '2017-01-01' AND ts < TIMESTAMP '2018-09-01'
  AND dlv + INTERVAL 180 DAY <= TIMESTAMP '2018-08-23'
GROUP BY 1 ORDER BY 1;
