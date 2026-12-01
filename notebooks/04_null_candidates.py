# %% [md]
# # A3. Effects we would expect, tested honestly
#
# Two hypotheses were fixed in the approved plan before any of these outcomes were computed. Whatever comes out is
# reported. Data: `sql/04_first_delivery_repeat.sql` (H3a) and `sql/02_cohort_retention.sql` (H3b).
#
# **H3a. Does a late first delivery make a client less likely to buy again?**
# - H0: the 180-day repeat rate after the first delivery is the same for late and on-time first orders.
#   H1: it differs (two-sided). Two-proportion z-test, alpha 0.05.
# - Smallest effect that matters, set before testing: **±1.0 percentage point**. On a ~2% base rate that is about half
#   of all repeat purchases, roughly the size of effect that would change a decision. If p ≥ 0.05, a TOST equivalence
#   test asks whether the 90% CI sits inside ±1.0 pp ("no meaningful effect") or not ("inconclusive").
#
# **H3b. Are clients acquired in the Black Friday month (Nov 2017) less loyal?**
# - H0: Nov 2017's 180-day repeat rate equals that of Oct + Dec 2017 pooled. H1: it differs (two-sided).
#   Two-proportion z-test, alpha 0.05, same ±1.0 pp equivalence margin.
# - Disclosure: notebook 02 showed the per-cohort rates descriptively before this test ran. The hypothesis, comparison
#   groups and test were fixed in the plan; the margin is the one set for H3a.
#
# **Multiple testing.** H2 (notebook 03), H3a and H3b are the three pre-registered tests. Holm's correction is applied
# across them at the end.

# %%
import numpy as np, pandas as pd, matplotlib.pyplot as plt
import statsmodels.formula.api as smf
from statsmodels.stats.proportion import proportions_ztest, confint_proportions_2indep
from statsmodels.stats.power import NormalIndPower
from statsmodels.stats.proportion import proportion_effectsize
from statsmodels.stats.multitest import multipletests
from scipy.stats import norm, mannwhitneyu
from sqlutil import connect, run
import style; style.apply()
con = connect()
MARGIN = 0.010

def two_prop(k1, n1, k0, n0, margin=MARGIN):
    """Group 1 minus group 0: z-test, 95% CI (Newcombe), TOST with a 90% CI."""
    z, p = proportions_ztest([k1, k0], [n1, n0])
    lo95, hi95 = confint_proportions_2indep(k1, n1, k0, n0, method="newcomb", alpha=0.05)
    lo90, hi90 = confint_proportions_2indep(k1, n1, k0, n0, method="newcomb", alpha=0.10)
    diff = k1 / n1 - k0 / n0
    se = np.sqrt((k1/n1) * (1 - k1/n1) / n1 + (k0/n0) * (1 - k0/n0) / n0)
    p_tost = max(1 - norm.cdf((diff + margin) / se), norm.cdf((diff - margin) / se))
    return pd.Series({"n1": n1, "rate1": k1 / n1, "n0": n0, "rate0": k0 / n0, "diff": diff,
                      "ci95_low": lo95, "ci95_high": hi95, "z": z, "p": p,
                      "ci90_low": lo90, "ci90_high": hi90, "p_tost": p_tost,
                      "equivalent within ±1pp": (lo90 > -margin) and (hi90 < margin)})

# %% [md]
# ## H3a. Power, computed from group sizes only (before the outcome)
# Base rate: the overall 180-day repeat rate from notebook 02 (1.97%), which does not depend on lateness.

# %%
sizes = run(con, "04_first_delivery_repeat.sql", "group_sizes").set_index("late").n_people
n_on, n_late, base = int(sizes[0]), int(sizes[1]), 0.0197
pw = NormalIndPower()
mde = next(d for d in np.arange(0.0005, 0.02, 0.0005)
           if pw.power(proportion_effectsize(base, base - d), nobs1=n_late, ratio=n_on / n_late, alpha=0.05) >= 0.8)
print(f"n late = {n_late:,}, n on time = {n_on:,}")
print(f"Smallest drop detectable with 80% power: {mde*100:.2f} pp (from {base:.2%} to {base-mde:.2%})")
print(f"Power to detect the 1.0 pp margin: {pw.power(proportion_effectsize(base, base - MARGIN), nobs1=n_late, ratio=n_on/n_late, alpha=0.05):.0%}")

# %% [md]
# ## H3a. Result

# %%
a = run(con, "04_first_delivery_repeat.sql", "first_order_level")
assert len(a) == a.customer_unique_id.nunique() == n_on + n_late
k1, n1 = int(a.loc[a.late == 1, "repeat_180d"].sum()), int((a.late == 1).sum())
k0, n0 = int(a.loc[a.late == 0, "repeat_180d"].sum()), int((a.late == 0).sum())
h3a = two_prop(k1, n1, k0, n0)
h3a

# %% [md]
# Adjusted check: logistic regression with state, purchase month and log order value, because late deliveries
# cluster by region and season, and repeat rates may too.

# %%
a["log_value"] = np.log1p(a.order_value.fillna(a.order_value.median()))
a["month"] = a.purchase_month.astype(str)
big = a.customer_state.value_counts()
a["state"] = np.where(a.customer_state.isin(big[big >= 300].index), a.customer_state, "other")
m = smf.logit("repeat_180d ~ late + C(state) + C(month) + log_value", a).fit(disp=0)
lo, hi = np.exp(m.conf_int().loc["late"])
print(f"Adjusted odds ratio for a late first delivery: {np.exp(m.params.late):.2f} (95% CI {lo:.2f} to {hi:.2f}), p = {m.pvalues.late:.3f}")

# %% [md]
# **Reading H3a.** Not significant does not mean "no effect". The point estimate is a relative drop of about a quarter,
# and the data cannot tell it apart from zero. How many late first orders would a study need to detect a drop of the
# size observed?

# %%
obs = -h3a["diff"]
need = pw.solve_power(proportion_effectsize(h3a.rate0, h3a.rate0 - obs), alpha=0.05, power=0.8, ratio=n_on / n_late)
print(f"Observed: {h3a.rate1:.2%} vs {h3a.rate0:.2%}, a relative drop of {obs / h3a.rate0:.0%}")
print(f"Late first orders needed for 80% power at that size: {need:,.0f} (we have {n_late:,}, {need / n_late:.1f}× more)")

# %% [md]
# ## H3b. Black Friday cohort vs its neighbours

# %%
cust = run(con, "02_cohort_retention.sql", "customer_level")
c3 = cust[cust.cohort_month.astype(str).isin(["2017-10-01", "2017-11-01", "2017-12-01"])].copy()
assert c3.repeat_180d.notna().all()          # all three cohorts have full 180-day follow-up
nov = c3[c3.cohort_month.astype(str) == "2017-11-01"].repeat_180d
nbr = c3[c3.cohort_month.astype(str) != "2017-11-01"].repeat_180d
h3b = two_prop(int(nov.sum()), len(nov), int(nbr.sum()), len(nbr))
print(c3.groupby(c3.cohort_month.astype(str)).repeat_180d.agg(["size", "sum", "mean"]).round(4).to_string()); print()
h3b

# %% [md]
# ## Holm correction across the three pre-registered tests

# %%
d2 = run(con, "03_late_delivery_reviews.sql", "order_level")
p_h2 = mannwhitneyu(d2.loc[d2.late == 1, "review_score"], d2.loc[d2.late == 0, "review_score"]).pvalue
pvals = pd.Series({"H2 late delivery → review score": p_h2, "H3a late first delivery → repeat": h3a.p,
                   "H3b Black Friday cohort → repeat": h3b.p})
reject, p_holm, _, _ = multipletests(pvals, alpha=0.05, method="holm")
pd.DataFrame({"p raw": pvals, "p Holm": p_holm, "reject H0 at 0.05": reject})

# %% [md]
# ## Chart: both differences with their 95% and 90% CIs against the ±1 pp margin

# %%
fig, ax = plt.subplots(figsize=(8, 2.8))
rows = [("H3a  Late vs on-time first delivery", h3a), ("H3b  Nov 2017 vs Oct + Dec 2017 cohorts", h3b)]
ax.axvspan(-MARGIN * 100, MARGIN * 100, color="#eef4fc", zorder=0)
ax.axvline(0, color=style.GRAY, lw=1)
for i, (lab, r) in enumerate(rows):
    y = len(rows) - 1 - i
    ax.plot([r.ci95_low * 100, r.ci95_high * 100], [y, y], color=style.BLUE, lw=2, solid_capstyle="round")
    ax.plot([r.ci90_low * 100, r.ci90_high * 100], [y, y], color=style.BLUE, lw=6, alpha=0.45, solid_capstyle="round")
    ax.plot(r["diff"] * 100, y, "o", color=style.BLUE, ms=8, mec="white", mew=2)
    ax.text(r.ci95_high * 100 + 0.08, y, f"{r['diff']*100:+.2f} pp  (p = {r.p:.2f})", va="center", fontsize=8.5)
ax.set_yticks(range(len(rows)), [l for l, _ in rows][::-1]); ax.set_ylim(-0.7, len(rows) - 0.3)
ax.set_xlim(-1.6, 1.9); ax.set_xlabel("Difference in 180-day repeat rate (percentage points)")
ax.text(-0.98, len(rows) - 0.45, "±1 pp: smallest effect that matters", fontsize=7.5, color=style.TEXT2)
ax.set_title("Neither difference is significant; the intervals sit inside the ±1 pp band", pad=10)
ax.grid(axis="y", visible=False)
fig.savefig("figures/a3_null_results.png"); plt.show()
