-- 06_ab_test.sql — randomized A/B test: ad vs PSA (marketing_AB.csv, table ab_test)
-- Read-only: every query here is a SELECT.
--
-- Definitions (fixed in the approved plan before any test ran):
--   unit        = one user (user_id); treatment = test_group 'ad', control = 'psa'
--   outcome     = converted (TRUE/FALSE), one value per user
--   exposure    = total_ads, most_ads_day, most_ads_hour. Measured DURING the test, so they are
--                 used only for the balance check and exploratory subgroups, never as outcomes.

-- check: 6.1 data_quality
-- grain: one row (whole table)
SELECT
    COUNT(*)                                        AS n_rows,
    COUNT(DISTINCT user_id)                         AS n_users,
    COUNT(*) - COUNT(user_id)                       AS null_user_id,
    COUNT(*) - COUNT(test_group)                    AS null_group,
    COUNT(*) - COUNT(converted)                     AS null_converted,
    COUNT(*) - COUNT(total_ads)                     AS null_total_ads,
    COUNT(*) - COUNT(most_ads_day)                  AS null_day,
    COUNT(*) - COUNT(most_ads_hour)                 AS null_hour,
    COUNT(*) FILTER (WHERE test_group NOT IN ('ad', 'psa'))       AS bad_group,
    COUNT(*) FILTER (WHERE total_ads < 1)                         AS ads_below_1,
    COUNT(*) FILTER (WHERE most_ads_hour NOT BETWEEN 0 AND 23)    AS bad_hour,
    COUNT(*) FILTER (WHERE most_ads_day NOT IN ('Monday','Tuesday','Wednesday','Thursday',
                                                'Friday','Saturday','Sunday')) AS bad_day,
    MIN(total_ads) AS min_ads, MAX(total_ads) AS max_ads
FROM ab_test;

-- check: 6.2 csv_match
-- grain: one row per test group, table vs raw CSV (the CSV is read directly, not modified)
WITH tbl AS (
    SELECT test_group, COUNT(*) AS n, SUM(converted::INT) AS conv, SUM(total_ads) AS ads
    FROM ab_test GROUP BY 1
),
csv AS (
    SELECT "test group" AS test_group, COUNT(*) AS n, SUM(converted::INT) AS conv,
           SUM("total ads") AS ads
    FROM read_csv_auto('data/raw/marketing_AB.csv') GROUP BY 1
)
SELECT t.test_group, t.n AS n_table, c.n AS n_csv, t.conv = c.conv AS conv_match,
       t.ads = c.ads AS ads_match
FROM tbl t FULL JOIN csv c USING (test_group)
ORDER BY 1;

-- check: 6.3 group_sizes
-- grain: one row per test group (sizes only; no outcome)
SELECT test_group, COUNT(*) AS n_users
FROM ab_test GROUP BY 1 ORDER BY 1;

-- check: 6.4 exposure_by_group
-- grain: one row per user, exposure columns only (no outcome), for the balance check
SELECT test_group, total_ads, most_ads_day, most_ads_hour
FROM ab_test;

-- check: 6.5 primary
-- grain: one row per test group: users and conversions
SELECT test_group,
       COUNT(*)                AS n_users,
       SUM(converted::INT)     AS conversions,
       AVG(converted::INT)     AS conv_rate,
       SUM(total_ads)          AS total_ads
FROM ab_test
GROUP BY 1 ORDER BY 1;

-- check: 6.6 user_level
-- grain: one row per user (for bootstrap, subgroup and regression work)
SELECT user_id,
       (test_group = 'ad')::INT AS ad,
       converted::INT           AS converted,
       total_ads, most_ads_day, most_ads_hour
FROM ab_test;
