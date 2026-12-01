# %% [md]
# # A2. Do late deliveries lower review scores?
#
# **Stated before looking at results** (plan approved 2026-11-29):
# - **H0:** late and on-time orders have the same review-score distribution.
# - **H1:** they differ (two-sided; the plan's expectation is that late scores are lower).
# - **Test:** Mann-Whitney U on the 1–5 score (ordinal, very skewed). **Alpha = 0.05**, Holm-corrected with H3a and
#   H3b in notebook 04.
# - **Effect sizes, each with a 95% CI:** difference in mean score (bootstrap), difference in the share of 1–2 star
#   reviews (Wald), and Cliff's delta.
# - **Confounders:** region, category, order value and purchase month, via regression.
# - Data: `sql/03_late_delivery_reviews.sql`. Late = delivered on a later calendar day than promised.

# %%
import numpy as np, pandas as pd, matplotlib.pyplot as plt
import statsmodels.formula.api as smf
from scipy.stats import mannwhitneyu
from sqlutil import connect, run
import style; style.apply()
con = connect()
SQL = "03_late_delivery_reviews.sql"
d = run(con, SQL, "order_level")
rng = np.random.default_rng(20261129)

# %% [md]
# ## Sanity checks
# One row per order; the row count matches a direct count of eligible delivered orders that have a review; the joins
# added no rows; every order has a value and a score.

# %%
direct = con.execute("""
    SELECT COUNT(*) FROM orders o
    WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_purchase_timestamp >= '2017-01-01' AND o.order_purchase_timestamp < '2018-09-01'
      AND EXISTS (SELECT 1 FROM order_reviews r WHERE r.order_id = o.order_id)""").fetchall()[0][0]
chk = pd.Series({"rows": len(d), "distinct orders": d.order_id.nunique(), "direct count": direct,
                 "missing order_value": int(d.order_value.isna().sum()), "missing score": int(d.review_score.isna().sum())})
assert chk["rows"] == chk["distinct orders"] == chk["direct count"]
print(chk.to_string()); print()
print(run(con, SQL, "late_flag_comparison").to_string(index=False))

# %% [md]
# ## Group sizes and score distributions

# %%
grp = d.groupby("late").agg(n=("review_score", "size"), mean_score=("review_score", "mean"),
                            median_score=("review_score", "median"), share_1_2=("low_score", "mean"),
                            share_5=("review_score", lambda s: (s == 5).mean()))
grp.index = grp.index.map({0: "on time", 1: "late"})
dist = pd.crosstab(d.late.map({0: "on time", 1: "late"}), d.review_score, normalize="index")
display(grp.round(3)); display((dist * 100).round(1))

# %% [md]
# ## Primary test and effect sizes

# %%
late, ontime = d.loc[d.late == 1, "review_score"].to_numpy(), d.loc[d.late == 0, "review_score"].to_numpy()
u, p_mw = mannwhitneyu(late, ontime, alternative="two-sided")
cliffs = 2 * u / (len(late) * len(ontime)) - 1          # P(late > on time) - P(late < on time)

mean_diff = late.mean() - ontime.mean()
boot = np.array([rng.choice(late, len(late)).mean() - rng.choice(ontime, len(ontime)).mean() for _ in range(2000)])
mean_ci = np.percentile(boot, [2.5, 97.5])

# Cliff's delta CI by bootstrap on 20k subsamples per group (full U per resample is slow)
def cliff(a, b):
    return 2 * mannwhitneyu(a, b).statistic / (len(a) * len(b)) - 1
cl_boot = np.array([cliff(rng.choice(late, len(late)), rng.choice(ontime, 20000)) for _ in range(300)])
cl_ci = np.percentile(cl_boot, [2.5, 97.5])

p1, p0 = (late <= 2).mean(), (ontime <= 2).mean()
se = np.sqrt(p1 * (1 - p1) / len(late) + p0 * (1 - p0) / len(ontime))
low_diff, low_ci = p1 - p0, (p1 - p0 - 1.96 * se, p1 - p0 + 1.96 * se)
se_log = np.sqrt((1 - p1) / (p1 * len(late)) + (1 - p0) / (p0 * len(ontime)))   # CI of a risk ratio on the log scale
rr_ci = np.exp(np.log(p1 / p0) + np.array([-1.96, 1.96]) * se_log)

res = pd.DataFrame({
    "estimate": [mean_diff, low_diff, p1 / p0, cliffs],
    "ci_low": [mean_ci[0], low_ci[0], rr_ci[0], cl_ci[0]], "ci_high": [mean_ci[1], low_ci[1], rr_ci[1], cl_ci[1]]},
    index=["mean score difference (late − on time)", "share of 1–2 star reviews: difference",
           "share of 1–2 star reviews: ratio", "Cliff's delta"])
fmt_p = lambda p: "< 1e-300 (below floating-point precision)" if p == 0 else f"{p:.3g}"
print(f"Mann-Whitney U = {u:,.0f}, two-sided p {fmt_p(p_mw)}  (n late = {len(late):,}, n on time = {len(ontime):,})")
print(f"1–2 star share: late {p1:.1%} vs on time {p0:.1%}")
res.round(3)

# %% [md]
# ## Dose-response: does it get worse the later the order is?

# %%
bins = [-np.inf, -8, 0, 3, 7, 14, np.inf]
labels = ["8+ days early", "0–7 days early", "1–3 days late", "4–7 days late", "8–14 days late", "15+ days late"]
d["lateness"] = pd.cut(d.days_late, bins=bins, labels=labels)
dose = d.groupby("lateness", observed=True).agg(n=("review_score", "size"), mean_score=("review_score", "mean"),
                                                 share_1_2=("low_score", "mean"))
dose["ci95_mean"] = 1.96 * d.groupby("lateness", observed=True).review_score.std() / np.sqrt(dose.n)
dose.round(3)

# %% [md]
# ## Does the effect survive confounders?
# Late deliveries cluster in some states (far from sellers in São Paulo), some categories and some months
# (Black Friday, Carnival). OLS on the score with robust (HC3) standard errors adjusts for these. The 20 largest
# categories are kept, the rest are pooled as "other". Logistic regression does the same for the 1–2 star outcome.

# %%
top = d.category.value_counts().index[:20]
d["cat"] = np.where(d.category.isin(top), d.category, "other")
d["log_value"] = np.log1p(d.order_value)
d["month"] = d.purchase_month.astype(str)
f_adj = "review_score ~ late + C(customer_state) + C(cat) + log_value + C(month) + n_items + n_sellers"
ols_raw = smf.ols("review_score ~ late", d).fit(cov_type="HC3")
ols_adj = smf.ols(f_adj, d).fit(cov_type="HC3")
logit_adj = smf.logit(f_adj.replace("review_score", "low_score"), d).fit(disp=0)
adj = pd.DataFrame({
    "late coefficient": [ols_raw.params.late, ols_adj.params.late, np.exp(logit_adj.params.late)],
    "ci_low": [ols_raw.conf_int().loc["late", 0], ols_adj.conf_int().loc["late", 0], np.exp(logit_adj.conf_int().loc["late", 0])],
    "ci_high": [ols_raw.conf_int().loc["late", 1], ols_adj.conf_int().loc["late", 1], np.exp(logit_adj.conf_int().loc["late", 1])],
    "p": [ols_raw.pvalues.late, ols_adj.pvalues.late, logit_adj.pvalues.late]},
    index=["OLS score, unadjusted", "OLS score, adjusted", "Logit 1–2 stars, adjusted (odds ratio)"])
adj.round(4)

# %% [md]
# ## Sensitivity checks
# 1. Drop reviews written before the parcel arrived (the survey goes out around the promised date, so for a late order
#    the client may be rating an order they have not received).
# 2. Single-seller orders only (a multi-seller order can be partly late).

# %%
def mdiff(df):
    a, b = df.loc[df.late == 1, "review_score"], df.loc[df.late == 0, "review_score"]
    return pd.Series({"n late": len(a), "n on time": len(b), "mean diff": a.mean() - b.mean(),
                      "p (Mann-Whitney)": mannwhitneyu(a, b).pvalue})
print("Reviews written before delivery:", f"{d.reviewed_before_delivery.mean():.1%} of all,",
      f"{d.loc[d.late==1,'reviewed_before_delivery'].mean():.1%} of late,",
      f"{d.loc[d.late==0,'reviewed_before_delivery'].mean():.1%} of on time")
pd.DataFrame({"all": mdiff(d), "reviewed after delivery": mdiff(d[d.reviewed_before_delivery == 0]),
              "single-seller orders": mdiff(d[d.n_sellers == 1])}).T.round(4)

# %% [md]
# Most late orders were rated before they arrived, so the headline mixes two things: rating an order that has not come
# yet, and rating an order that came late. The adjusted model on reviews written after delivery isolates the second.

# %%
after = d[d.reviewed_before_delivery == 0]
m_after = smf.ols(f_adj, after).fit(cov_type="HC3")
lo, hi = m_after.conf_int().loc["late"]
print(f"Adjusted late effect, reviews written after delivery: {m_after.params.late:.3f} stars (95% CI {lo:.3f} to {hi:.3f}), p {fmt_p(m_after.pvalues.late)}")
after.groupby("lateness", observed=True).agg(n=("review_score", "size"), mean_score=("review_score", "mean"),
                                             share_1_2=("low_score", "mean")).round(3)

# %% [md]
# ## Chart

# %%
fig, ax = plt.subplots(figsize=(8.4, 4.2))
x = np.arange(len(dose))
colors = [style.BLUE] * 2 + [style.ORANGE] * 4
ax.bar(x, dose.share_1_2 * 100, color=colors, width=0.62)
for i, (v, n) in enumerate(zip(dose.share_1_2, dose.n)):
    ax.text(i, v * 100 + 1.2, f"{v:.0%}", ha="center", fontsize=9, color=style.TEXT, fontweight="bold")
ax.set_xticks(x, [f"{lab}\nn={n:,}" for lab, n in zip(dose.index, dose.n)], fontsize=8)
ax.set_ylabel("% of orders rated 1 or 2 stars"); ax.set_ylim(0, max(dose.share_1_2) * 100 + 9)
ax.set_title("Late orders get 1–2 stars far more often, and it gets worse the later they are", pad=10)
ax.text(0, 1.01, "Blue: delivered on or before the promised day (0 = on the day). Orange: late. Delivered orders, Jan 2017–Aug 2018.", transform=ax.transAxes, fontsize=7.5, color=style.TEXT2)
ax.grid(axis="x", visible=False)
fig.savefig("figures/a2_low_scores_by_lateness.png"); plt.show()
