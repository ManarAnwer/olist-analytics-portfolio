# %% [md]
# # A4. Do ads cause conversions? A randomized ad vs PSA test
#
# Data: `sql/06_ab_test.sql` on table `ab_test` (Kaggle faviovaz/marketing-ab-testing). Users were randomly
# assigned to see real ads (`ad`) or a public service announcement in the same slots (`psa`, the control).
# Everything below was fixed in the approved plan before any test ran.
#
# **Pre-registered primary hypothesis**
# - Metric: conversion rate per user.
# - H0: conversion(ad) = conversion(psa). H1: they differ (two-sided).
# - Test: two-proportion z-test, alpha 0.05. Report absolute lift (pp) and relative lift with 95% CIs,
#   confirmed by a bootstrap because the PSA group is small.
#
# **Exploratory (not confirmatory):** lift within bands of ad exposure, by day and by hour, with
# Benjamini-Hochberg correction. Exposure is measured during the test, so these are descriptive.
#
# **Disclosure:** the first group-size query in planning also printed raw conversion by group. The plan was
# written and approved after that and does not depend on it.

# %%
import os, numpy as np, pandas as pd, matplotlib.pyplot as plt
import statsmodels.formula.api as smf
from scipy.stats import norm, chi2_contingency, ks_2samp, chi2
from statsmodels.stats.proportion import proportions_ztest, confint_proportions_2indep
from statsmodels.stats.power import NormalIndPower
from statsmodels.stats.proportion import proportion_effectsize
from statsmodels.stats.multitest import multipletests
from sqlutil import connect, run, ROOT
import style; style.apply()
os.chdir(ROOT)          # 6.2 reads the raw CSV by its path from the project root
con = connect()
pd.set_option("display.width", 200)
DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

# %% [md]
# ## 1. Data checks
# Expect: one row per user, no nulls, no impossible values, and the table identical to the raw CSV.

# %%
dq = run(con, "06_ab_test.sql", "data_quality").T
dq

# %%
match = run(con, "06_ab_test.sql", "csv_match")
assert (match.n_table == match.n_csv).all() and match.conv_match.all() and match.ads_match.all()
assert dq.loc["n_rows", 0] == dq.loc["n_users", 0]
match

# %% [md]
# ## 2. Randomization check
# The dataset does not document the intended split, so a sample ratio mismatch (SRM) test has no expected
# ratio to test against. The observed split is reported, and balance is checked on exposure instead: if
# assignment was random, both groups should look alike on how many ads they saw and when.
#
# With 564k vs 24k users, a p-value flags differences far too small to matter, so the main yardstick is the
# **standardized mean difference (SMD)**; |SMD| < 0.1 is the usual threshold for "balanced".

# %%
sizes = run(con, "06_ab_test.sql", "group_sizes").set_index("test_group").n_users
n_ad, n_psa = int(sizes["ad"]), int(sizes["psa"])
print(f"ad {n_ad:,} ({n_ad/(n_ad+n_psa):.2%})   psa {n_psa:,} ({n_psa/(n_ad+n_psa):.2%})")
# What a 96/4 design would look like, for reference only (not a documented target):
exp = (n_ad + n_psa) * 0.04
print(f"vs a nominal 96/4 split: psa expected {exp:,.0f}, chi-square p = "
      f"{chi2.sf((n_psa-exp)**2/exp + (n_ad-(n_ad+n_psa-exp))**2/(n_ad+n_psa-exp), 1):.2f}")

# %%
ex = run(con, "06_ab_test.sql", "exposure_by_group")
def smd(x1, x0):
    return (x1.mean() - x0.mean()) / np.sqrt((x1.var() + x0.var()) / 2)
a_, p_ = ex[ex.test_group == "ad"], ex[ex.test_group == "psa"]
bal = pd.DataFrame({
    "ad": [a_.total_ads.mean(), a_.total_ads.median(), np.log(a_.total_ads).mean(), a_.most_ads_hour.mean()],
    "psa": [p_.total_ads.mean(), p_.total_ads.median(), np.log(p_.total_ads).mean(), p_.most_ads_hour.mean()],
    "SMD": [smd(a_.total_ads, p_.total_ads), np.nan, smd(np.log(a_.total_ads), np.log(p_.total_ads)),
            smd(a_.most_ads_hour, p_.most_ads_hour)],
}, index=["total ads, mean", "total ads, median", "log total ads, mean", "most-ads hour, mean"])
print(bal.round(3))
print(f"KS test on total ads: D = {ks_2samp(a_.total_ads, p_.total_ads).statistic:.3f}, "
      f"p = {ks_2samp(a_.total_ads, p_.total_ads).pvalue:.3g}")
day_tab = pd.crosstab(ex.most_ads_day, ex.test_group).loc[DAYS]
hour_tab = pd.crosstab(ex.most_ads_hour, ex.test_group)
for name, tab in [("day", day_tab), ("hour", hour_tab)]:
    c2, p, dof, _ = chi2_contingency(tab)
    v = np.sqrt(c2 / tab.values.sum())          # Cramer's V (2 columns)
    print(f"most-ads {name}: chi-square p = {p:.3g}, Cramer's V = {v:.3f}")
(day_tab / day_tab.sum()).round(3)

# %% [md]
# ## 3. Power and minimum detectable effect (group sizes and control baseline only)

# %%
prim = run(con, "06_ab_test.sql", "primary").set_index("test_group")
assert prim.n_users.sum() == dq.loc["n_rows", 0]
base = prim.loc["psa", "conv_rate"]
pw = NormalIndPower()
mde = next(d for d in np.arange(0.0001, 0.02, 0.0001)
           if pw.power(proportion_effectsize(base + d, base), nobs1=n_psa, ratio=n_ad / n_psa, alpha=0.05) >= 0.8)
print(f"control baseline {base:.3%}; MDE at 80% power = {mde*100:.2f} pp ({mde/base:.0%} relative)")

# %% [md]
# ## 4. Primary result

# %%
k1, n1 = int(prim.loc["ad", "conversions"]), n_ad
k0, n0 = int(prim.loc["psa", "conversions"]), n_psa
p1, p0 = k1 / n1, k0 / n0
z, p = proportions_ztest([k1, k0], [n1, n0])
lo, hi = confint_proportions_2indep(k1, n1, k0, n0, method="newcomb")
# relative lift: CI on log risk ratio
se_lrr = np.sqrt(1/k1 - 1/n1 + 1/k0 - 1/n0)
rr = p1 / p0; rr_lo, rr_hi = np.exp(np.log(rr) + np.array([-1, 1]) * 1.96 * se_lrr)
primary = pd.Series({"ad rate": p1, "psa rate": p0, "lift pp": (p1 - p0) * 100, "lift pp 95% lo": lo * 100,
                     "lift pp 95% hi": hi * 100, "relative lift": rr - 1, "rel 95% lo": rr_lo - 1,
                     "rel 95% hi": rr_hi - 1, "z": z, "p": p})
primary.round(5)

# %% [md]
# Bootstrap check (10,000 resamples within each group).

# %%
rng = np.random.default_rng(42)
B = 10_000
bd = rng.binomial(n1, p1, B) / n1 - rng.binomial(n0, p0, B) / n0
br = (rng.binomial(n1, p1, B) / n1) / (rng.binomial(n0, p0, B) / n0) - 1
print(f"bootstrap lift: {np.percentile(bd, 2.5)*100:.3f} to {np.percentile(bd, 97.5)*100:.3f} pp; "
      f"relative {np.percentile(br, 2.5):.1%} to {np.percentile(br, 97.5):.1%}")

# %% [md]
# Robustness: the day mix differs slightly between groups (Cramer's V 0.02; e.g. Thursday 16.6% of PSA users vs
# 14.0% of ad users). A logistic model adjusted for exposure checks the lift does not come from that imbalance.
# Exposure is measured during the test, so this is a check, not the primary estimate.

# %%
u = run(con, "06_ab_test.sql", "user_level")
assert len(u) == u.user_id.nunique() == n1 + n0
u["log_ads"] = np.log(u.total_ads)
m_raw = smf.logit("converted ~ ad", data=u).fit(disp=0)
m_adj = smf.logit("converted ~ ad + log_ads + C(most_ads_day) + C(most_ads_hour)", data=u).fit(disp=0)
for name, m in [("unadjusted", m_raw), ("adjusted", m_adj)]:
    ci = np.exp(m.conf_int().loc["ad"])
    print(f"{name}: odds ratio {np.exp(m.params['ad']):.2f} (95% CI {ci[0]:.2f} to {ci[1]:.2f}), p = {m.pvalues['ad']:.2g}")

# %% [md]
# ## 5. Exploratory: does the lift differ by ad exposure, day or hour?
# Comparing ad vs PSA **inside** each band is a valid randomized comparison (exposure is balanced, section 2).
# The level of conversion across bands is not: heavy users convert more in both groups.

# %%
u["ads_q"] = pd.qcut(u.total_ads, 5, labels=False, duplicates="drop")
edges = u.groupby("ads_q").total_ads.agg(["min", "max"])
u["ads_band"] = u.ads_q.map(lambda q: f"Q{q+1}: {edges.loc[q,'min']}-{edges.loc[q,'max']} ads")

ads_ad_total = int(u.loc[u.ad == 1, "total_ads"].sum())
def lift_table(col, order=None):
    rows = []
    for g, d in u.groupby(col):
        a, c = d[d.ad == 1].converted, d[d.ad == 0].converted
        kA, nA, kC, nC = int(a.sum()), len(a), int(c.sum()), len(c)
        if kA + kC == 0:
            continue
        lo_, hi_ = confint_proportions_2indep(kA, nA, kC, nC, method="newcomb")
        _, pv = proportions_ztest([kA, kC], [nA, nC])
        adsA = int(d.loc[d.ad == 1, "total_ads"].sum())
        rows.append({col: g, "n_ad": nA, "n_psa": nC, "conv_psa": kC, "ads_share": adsA / ads_ad_total,
                     "extra_conv_per_1k_ads": (kA - nA * kC / nC) / adsA * 1000, "rate_ad": kA / nA, "rate_psa": kC / nC,
                     "lift_pp": (kA / nA - kC / nC) * 100, "lo": lo_ * 100, "hi": hi_ * 100, "p": pv})
    t = pd.DataFrame(rows).set_index(col)
    if order: t = t.loc[[o for o in order if o in t.index]]
    t["p_BH"] = multipletests(t.p, method="fdr_bh")[1]
    t["small psa cell (<30 conv)"] = t.conv_psa < 30
    return t

by_ads = lift_table("ads_band"); by_ads.round(4)

# %%
by_day = lift_table("most_ads_day", DAYS); by_day.round(4)

# %%
by_hour = lift_table("most_ads_hour"); by_hour.round(4)

# %% [md]
# Pooled light-to-moderate users (Q1-Q4, 1-33 ads) vs heavy users (Q5): the two segments the band table suggests.

# %%
u["heavy"] = np.where(u.ads_q == 4, "Q5 heavy (34+ ads)", "Q1-Q4 (1-33 ads)")
by_seg = lift_table("heavy"); by_seg.round(4)

# %% [md]
# The hour-level model below has PSA cells with zero conversions (hours 0-2, 4-6), so its fit does not fully
# converge; its p-value is a rough guide only.
#
# Formal test of whether the lift differs across bands: likelihood-ratio test of the treatment × band
# interaction in a logistic model (the omnibus test, one per dimension), BH-corrected across the three.

# %%
def lr_interaction(col):
    base_m = smf.logit(f"converted ~ ad + C({col})", data=u).fit(disp=0)
    full_m = smf.logit(f"converted ~ ad * C({col})", data=u).fit(disp=0)
    lr = 2 * (full_m.llf - base_m.llf); df = full_m.df_model - base_m.df_model
    return lr, df, chi2.sf(lr, df)
inter = pd.DataFrame([lr_interaction(c) for c in ["ads_q", "most_ads_day", "most_ads_hour"]],
                     index=["ad exposure quintile", "most-ads day", "most-ads hour"], columns=["LR", "df", "p"])
inter["p_BH"] = multipletests(inter.p, method="fdr_bh")[1]
inter.round(4)

# %% [md]
# ## 6. What the lift is worth

# %%
inc_conv = k1 - n1 * p0                       # extra conversions among ad users vs the control rate
ads_shown = int(prim.loc["ad", "total_ads"])
per_1k_users = (p1 - p0) * 1000
per_1k_ads = inc_conv / ads_shown * 1000
lo_1k_ads = lo * n1 / ads_shown * 1000
print(f"incremental conversions in the test: {inc_conv:,.0f} of {k1:,} ad-group conversions ({inc_conv/k1:.0%})")
print(f"per 1,000 users exposed: {per_1k_users:.2f} (95% CI {lo*1000:.2f} to {hi*1000:.2f})")
print(f"ads shown to ad group: {ads_shown:,}; per 1,000 ads: {per_1k_ads:.3f} extra conversions "
      f"(conservative, CI low end: {lo_1k_ads:.3f})")
print(f"break-even: ads pay if value per conversion > CPM / {per_1k_ads:.3f} = {1/per_1k_ads:.1f} x CPM "
      f"(conservative: {1/lo_1k_ads:.1f} x CPM)")

# %% [md]
# Holdout for the next test. The PSA group costs conversions: its users would have converted more with ads.
# How small can the control group be and still detect the conservative lift (CI low end) at 80% power?

# %%
N = n1 + n0
lost = n0 * (p1 - p0)
need = next(m for m in range(500, N, 250)
            if pw.power(proportion_effectsize(base + lo, base), nobs1=m, ratio=(N - m) / m, alpha=0.05) >= 0.8)
print(f"conversions forgone in this test's PSA group: {lost:,.0f}")
print(f"control size for 80% power on a {lo*100:.2f} pp lift: {need:,} ({need/N:.1%} of users)")
# Within light users (Q1-Q4) only: control size for 80% power to detect a 0.1 pp lift on their baseline
lt = u[u.ads_q < 4]; b_lt = lt.loc[lt.ad == 0, "converted"].mean()
need_lt = next(m for m in range(1000, 5_000_000, 1000)
               if pw.power(proportion_effectsize(b_lt + 0.001, b_lt), nobs1=m, ratio=1, alpha=0.05) >= 0.8)
print(f"light users: baseline {b_lt:.2%}; a 50/50 test needs {need_lt:,} per arm to detect +0.1 pp")

# %% [md]
# ## Chart

# %%
fig, ax = plt.subplots(figsize=(7.2, 3.6))
labels = ["All users"] + list(by_ads.index)
vals = [primary["lift pp"]] + list(by_ads.lift_pp)
los = [primary["lift pp 95% lo"]] + list(by_ads.lo)
his = [primary["lift pp 95% hi"]] + list(by_ads.hi)
y = np.arange(len(labels))[::-1]
cols = [style.ORANGE] + [style.BLUE] * len(by_ads)
for yi, v, l, h, c in zip(y, vals, los, his, cols):
    ax.plot([l, h], [yi, yi], color=c, lw=2.2, solid_capstyle="round")
    ax.plot(v, yi, "o", color=c, ms=7)
    ax.text(h + 0.15, yi, f"{v:+.2f} pp", va="center", fontsize=9, color=style.TEXT2)
ax.axvline(0, color=style.GRAY, lw=1)
ax.set_yticks(y, labels); ax.set_xlabel("Conversion lift, ad minus PSA (percentage points, 95% CI)")
ax.set_title("Ads add 0.77 pp overall; all of it comes from the most-exposed fifth of users",
             loc="left", fontsize=10.5)
ax.grid(axis="y", visible=False)
fig.savefig(ROOT / "notebooks" / "figures" / "a4_ab_lift.png")
plt.show()
