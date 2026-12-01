# %% [md]
# # A1. Do clients come back? Cohort retention
#
# **Question.** Of the people who make a first purchase in a month, how many come back, and when?
#
# **Definitions** (fixed before computing retention, see `sql/02_cohort_retention.sql`): a person is a
# `customer_unique_id`; a purchase is any order not canceled or unavailable; a return is a later purchase
# placed at least 24 h after the first one; follow-up ends 2018-08-23. Cohorts: Jan 2017 to Aug 2018.
#
# This is descriptive, so there is no H0 here. The pre-registered test on cohorts (H3b, Black Friday) is in
# notebook 04.

# %%
import numpy as np, pandas as pd, matplotlib.pyplot as plt
from statsmodels.stats.proportion import proportion_confint
from sqlutil import connect, run
import style; style.apply()
con = connect()
SQL = "02_cohort_retention.sql"
cust = run(con, SQL, "customer_level")
mat = run(con, SQL, "retention_matrix")

# %% [md]
# ## Sanity checks
# 1. The customer table has one row per person (no fan-out).
# 2. Its row count reconciles with a direct count of first purchases in the window.
# 3. Every return happens at least 24 h after the first purchase and before the end of follow-up.

# %%
direct = con.execute("""
    WITH f AS (SELECT c.customer_unique_id, MIN(o.order_purchase_timestamp) AS first_ts
               FROM orders o JOIN customers c ON c.customer_id = o.customer_id
               WHERE o.order_status NOT IN ('canceled','unavailable') GROUP BY 1)
    SELECT COUNT(*) FROM f WHERE first_ts >= '2017-01-01' AND first_ts < '2018-09-01'""").fetchall()[0][0]
checks = pd.Series({
    "rows": len(cust),
    "distinct people": cust.customer_unique_id.nunique(),
    "direct count of first purchases in window": direct,
    "returns < 24 h after first purchase": int(((cust.first_return_ts - cust.first_ts) < pd.Timedelta(hours=24)).sum()),
    "returns after 2018-08-23": int((cust.first_return_ts >= "2018-08-23").sum()),
})
assert checks["rows"] == checks["distinct people"] == checks["direct count of first purchases in window"]
assert checks["returns < 24 h after first purchase"] == 0 and checks["returns after 2018-08-23"] == 0
checks

# %% [md]
# ## Headline: repeat rate within 90 and 180 days
# Only people observed for the full window are counted (first purchase at least 90 or 180 days before 2018-08-23),
# so recent cohorts are not penalised for having had less time.

# %%
def rate(s):
    s = s.dropna(); k, n = int(s.sum()), len(s)
    lo, hi = proportion_confint(k, n, method="wilson")
    return pd.Series({"n": n, "returned": k, "rate": k / n, "ci_low": lo, "ci_high": hi})
headline = pd.DataFrame({"90 days": rate(cust.repeat_90d), "180 days": rate(cust.repeat_180d)}).T
any_return = cust.first_return_ts.notna()
print(f"Ever returned by 2018-08-23: {any_return.sum():,} of {len(cust):,} ({any_return.mean():.2%})")
headline.style.format({"n": "{:,.0f}", "returned": "{:,.0f}", "rate": "{:.2%}", "ci_low": "{:.2%}", "ci_high": "{:.2%}"})

# %% [md]
# ## By cohort

# %%
rows = []
for m, g in cust.groupby("cohort_month"):
    r = {"cohort_month": m, "cohort_size": len(g)}
    for col, lab in [("repeat_90d", "r90"), ("repeat_180d", "r180")]:
        s = g[col].dropna()
        if len(s) == len(g):                      # only cohorts fully observed for this window
            k = int(s.sum()); lo, hi = proportion_confint(k, len(s), method="wilson")
            r.update({f"{lab}": k / len(s), f"{lab}_lo": lo, f"{lab}_hi": hi})
    rows.append(r)
by_cohort = pd.DataFrame(rows).set_index("cohort_month")
by_cohort.style.format({c: "{:.2%}" for c in by_cohort.columns if c != "cohort_size"} | {"cohort_size": "{:,}"}, na_rep="not yet observable")

# %% [md]
# Cohorts that are only partly observed for a window (some members bought too late) are shown as "not yet observable"
# rather than as an understated rate. Is the 180-day rate the same across the fully observed cohorts? A chi-square test of
# homogeneity answers that (exploratory, not one of the three pre-registered tests).

# %%
from scipy.stats import chi2_contingency
full = cust[cust.cohort_month.isin(by_cohort.dropna(subset=["r180"]).index)]
tab = pd.crosstab(full.cohort_month, full.repeat_180d)
chi2, p, dof, _ = chi2_contingency(tab)
print(f"Cohorts {tab.index.min():%b %Y}–{tab.index.max():%b %Y}: chi2 = {chi2:.1f}, dof = {dof}, p = {p:.3g}")
print(f"180-day rate range across these cohorts: {by_cohort.r180.min():.2%} to {by_cohort.r180.max():.2%}")

# %% [md]
# ## When do the few returners come back?

# %%
ret = cust.loc[any_return, ["first_ts", "first_return_ts"]]
days = (ret.first_return_ts - ret.first_ts).dt.days
obs180 = cust.repeat_180d.notna()
d180 = (cust.loc[obs180 & any_return, "first_return_ts"] - cust.loc[obs180 & any_return, "first_ts"]).dt.days
timing = pd.Series({
    "returners (any time)": len(days),
    "median days to return": days.median(),
    "share of 180-day returners back within 30 days": (d180[d180 <= 180] <= 30).mean(),
    "share of 180-day returners back within 90 days": (d180[d180 <= 180] <= 90).mean(),
})
timing

# %% [md]
# ## Retention matrix (calendar months after the first purchase)

# %%
heat = (mat.pivot(index="cohort_month", columns="month_number", values="pct_active")
        .reindex(index=sorted(cust.cohort_month.unique()), columns=range(1, 13)))
# A cohort-month with no returner has no row in the SQL output: it is 0 if that month is fully observed
# (ends before 2018-08-01), and stays missing (grey) otherwise.
for m in heat.index:
    for k in heat.columns:
        observed = (pd.Timestamp(m) + pd.DateOffset(months=k + 1)) <= pd.Timestamp("2018-08-01")
        if observed and np.isnan(heat.loc[m, k]): heat.loc[m, k] = 0.0
        if not observed: heat.loc[m, k] = np.nan
heat = heat.dropna(how="all")
fig, ax = plt.subplots(figsize=(8.6, 6.2))
from matplotlib.colors import LinearSegmentedColormap
cmap = LinearSegmentedColormap.from_list("blue", ["#ffffff"] + style.SEQ)
cmap.set_bad("#f5f5f5")
im = ax.imshow(heat.values * 100, aspect="auto", cmap=cmap, vmin=0, vmax=1.0)
ax.set_xticks(range(12), range(1, 13)); ax.set_yticks(range(len(heat)), [f"{d:%b %Y}" for d in heat.index])
ax.grid(False)
for i in range(heat.shape[0]):
    for j in range(heat.shape[1]):
        v = heat.values[i, j]
        if not np.isnan(v):
            ax.text(j, i, f"{v*100:.1f}", ha="center", va="center", fontsize=7,
                    color="#ffffff" if v * 100 > 0.6 else style.TEXT)
sizes = cust.groupby("cohort_month").size()
for i, m in enumerate(heat.index):
    ax.text(12.1, i, f"n={sizes[m]:,}", va="center", fontsize=7, color=style.TEXT2)
ax.set_xlabel("Months after first purchase")
ax.set_title("Fewer than 1 in 100 clients buy again in any later month", pad=12)
fig.colorbar(im, ax=ax, label="% of cohort buying in that month", shrink=0.6, pad=0.12)
ax.text(0, 1.01, "Grey: month not fully observed (data ends 2018-08-22). Returns < 24 h after first purchase excluded.",
        transform=ax.transAxes, fontsize=7.5, color=style.TEXT2)
fig.savefig("figures/a1_retention_heatmap.png"); plt.show()

# %%
print("Mean month-1 retention:", f"{heat[1].mean():.2%}", "| mean month-3:", f"{heat[3].mean():.2%}",
      "| mean month-6:", f"{heat[6].mean():.2%}")
