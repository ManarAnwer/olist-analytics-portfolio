# %% [md]
# # Naive vs correct SQL: measuring each trap
# Evidence for `reports/agent_sql_log.md`. Each cell runs a naive query next to the corrected one from `sql/`.

# %%
import pandas as pd
from sqlutil import connect, run, load_checks
con = connect()
S5 = "05_naive_vs_correct.sql"

# %% [md]
# ## Entry 1 (demo). Counting people by customer_id

# %%
run(con, S5, "repeat_by_customer_id")

# %% [md]
# ## Entry 2 (caught). Split baskets counted as repeat purchases
# Gap between a person's first and second purchase:

# %%
display(run(con, S5, "split_baskets"))
correct = load_checks("02_cohort_retention.sql")["customer_level"]
naive = correct.replace("AND p.ts >= f.first_ts + INTERVAL 24 HOUR", "AND p.ts > f.first_ts")
assert naive != correct
out = {}
for name, q in [("naive: any later order", naive), ("correct: later order >= 24 h after", correct)]:
    d = con.sql(q).df()
    out[name] = {"people who returned": int(d.first_return_ts.notna().sum()),
                 "90-day repeat rate": d.repeat_90d.mean(), "180-day repeat rate": d.repeat_180d.mean()}
pd.DataFrame(out).T

# %% [md]
# ## Entry 3 (caught). Late flag on timestamps vs calendar days

# %%
display(run(con, "03_late_delivery_reviews.sql", "late_flag_comparison"))
con.execute("""SELECT COUNT(*) AS estimates_with_a_time_part FROM orders
               WHERE strftime(order_estimated_delivery_date, '%H:%M:%S') <> '00:00:00'""").df()

# %% [md]
# ## Entry 4 (caught). Follow-up does not run to 2018-08-31

# %%
run(con, S5, "daily_orders_at_end").set_index("day").T

# %% [md]
# ## Entry 5 (demo). Averaging review scores after joining order_items

# %%
run(con, S5, "review_mean_after_items_join").round(4)
