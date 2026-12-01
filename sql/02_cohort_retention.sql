-- 02_cohort_retention.sql
-- Purpose: A1 cohort retention. Who comes back after their first purchase?
-- Engine: DuckDB, data/olist.duckdb opened READ-ONLY. Every statement is a SELECT.
-- Run: duckdb -readonly data/olist.duckdb < sql/02_cohort_retention.sql
--
-- Definitions (fixed before any retention number was computed):
--   person       = customer_unique_id (trap 1; customer_id is new for every order)
--   purchase     = an order whose status is NOT 'canceled' or 'unavailable'
--   first order  = earliest purchase per person over ALL data, incl. 2016, so a 2016 buyer
--                  is never miscounted as a 2017 "new" client
--   cohort       = calendar month of the first purchase; cohorts Jan 2017 .. Aug 2018 (trap 6)
--   return       = a later purchase placed >= 24 h after the first one. Orders within 24 h are
--                  mostly one basket split into several orders (see agent_sql_log.md, entry 2)
--   obs_end      = 2018-08-23 (exclusive). Daily orders fall from ~250 to <150 after 2018-08-22
--                  and to ~1/day in Sep 2018, so later days are not real follow-up time.

-- check: 2.1 customer_level
-- grain: one row per person in a Jan 2017 - Aug 2018 cohort
WITH purchases AS (
    SELECT c.customer_unique_id, o.order_id, o.order_purchase_timestamp AS ts
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id        -- 1:1, no fan-out (00 report, 2.4)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
firsts AS (
    SELECT customer_unique_id, MIN(ts) AS first_ts
    FROM purchases
    GROUP BY customer_unique_id
),
returns AS (            -- grain: one row per person; earliest genuine return
    SELECT f.customer_unique_id,
           MIN(p.ts) AS first_return_ts,
           COUNT(DISTINCT p.order_id) AS n_return_orders
    FROM firsts f
    JOIN purchases p
      ON p.customer_unique_id = f.customer_unique_id
     AND p.ts >= f.first_ts + INTERVAL 24 HOUR
     AND p.ts <  TIMESTAMP '2018-08-23'
    GROUP BY f.customer_unique_id
)
SELECT f.customer_unique_id,
       f.first_ts,
       date_trunc('month', f.first_ts)::DATE                        AS cohort_month,
       r.first_return_ts,
       COALESCE(r.n_return_orders, 0)                               AS n_return_orders,
       date_diff('day', f.first_ts, TIMESTAMP '2018-08-23')         AS days_observed,
       -- 90/180-day flags are NULL when the person has not been observed that long
       CASE WHEN f.first_ts + INTERVAL 90 DAY  <= TIMESTAMP '2018-08-23'
            THEN (r.first_return_ts IS NOT NULL
                  AND r.first_return_ts <= f.first_ts + INTERVAL 90 DAY)::INT END  AS repeat_90d,
       CASE WHEN f.first_ts + INTERVAL 180 DAY <= TIMESTAMP '2018-08-23'
            THEN (r.first_return_ts IS NOT NULL
                  AND r.first_return_ts <= f.first_ts + INTERVAL 180 DAY)::INT END AS repeat_180d
FROM firsts f
LEFT JOIN returns r USING (customer_unique_id)
WHERE f.first_ts >= TIMESTAMP '2017-01-01'
  AND f.first_ts <  TIMESTAMP '2018-09-01';

-- check: 2.2 retention_matrix
-- grain: one row per (cohort_month, month_number). month_number = calendar months after the
-- cohort month. A cell is kept only if that calendar month is fully observed (ends before obs_end),
-- so the last complete month is Jul 2018.
WITH purchases AS (
    SELECT c.customer_unique_id, o.order_purchase_timestamp AS ts
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
firsts AS (
    SELECT customer_unique_id, MIN(ts) AS first_ts,
           date_trunc('month', MIN(ts))::DATE AS cohort_month
    FROM purchases GROUP BY customer_unique_id
),
cohort_sizes AS (
    SELECT cohort_month, COUNT(*) AS cohort_size
    FROM firsts
    WHERE cohort_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
    GROUP BY cohort_month
),
active AS (             -- grain: one row per (person, month_number) with a genuine return
    SELECT DISTINCT f.customer_unique_id, f.cohort_month,
           date_diff('month', f.cohort_month, date_trunc('month', p.ts)::DATE) AS month_number
    FROM firsts f
    JOIN purchases p
      ON p.customer_unique_id = f.customer_unique_id
     AND p.ts >= f.first_ts + INTERVAL 24 HOUR
    WHERE f.cohort_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
      AND p.ts < TIMESTAMP '2018-08-01'          -- only fully observed calendar months
)
SELECT s.cohort_month, s.cohort_size, a.month_number,
       COUNT(DISTINCT a.customer_unique_id)                                   AS n_active,
       COUNT(DISTINCT a.customer_unique_id)::DOUBLE / s.cohort_size           AS pct_active
FROM cohort_sizes s
JOIN active a USING (cohort_month)
WHERE a.month_number >= 1
GROUP BY s.cohort_month, s.cohort_size, a.month_number
ORDER BY s.cohort_month, a.month_number;
