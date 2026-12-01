# 04 — Do ads cause conversions? A randomized ad vs PSA test

*Source: `sql/06_ab_test.sql`, `notebooks/06_ab_test.ipynb` (dataset: Kaggle faviovaz/marketing-ab-testing, 588,101 users). Hypothesis, test, alpha (0.05, two-sided) and the subgroup plan were fixed in the approved plan before any test ran.*

## Decision
**Ship: keep the ads running.** They cause a real lift. But that lift comes entirely from the heaviest-exposed fifth of users, so the next test should randomize ad frequency, not ads vs no ads.

## Key finding
| | Ad | PSA (control) | Lift, 95% CI | p |
|---|---|---|---|---|
| Users | 564,577 | 23,524 | | |
| Conversion | 2.55% | 1.79% | **+0.77 pp (+0.59 to +0.94)**, i.e. **+43% relative (+30% to +58%)** | < 0.001 (z = 7.4) |

A bootstrap gives the same interval (+0.60 to +0.94 pp). An adjusted logistic model gives an odds ratio of 1.48 (1.33 to 1.63) against 1.44 unadjusted, so the small day-mix imbalance doesn't explain the lift. Before the test, the minimum detectable lift was 0.26 pp at 80% power. The observed lift is three times that.

## Evidence
![Lift by exposure band](../notebooks/figures/a4_ab_lift.png)
- **The randomization looks sound.** The split is 96.0 / 4.0. Ad exposure is balanced (standardized difference 0.001 on mean ads, 0.04 on log ads, under the usual 0.1 threshold), and 19.9% vs 19.8% of each group are heavy users. Day and hour mixes differ only trivially (Cramér's V 0.02). Those tests are "significant" only because n is huge.
- **Exploratory: the lift is concentrated, not uniform.** It differs across exposure bands (interaction LR test p < 0.001, BH-adjusted). Users who saw 34+ ads gain **+3.80 pp** (6.0% → 9.8%). The other 80% of users, who saw 1–33 ads, show **no evidence of a lift**: +0.01 pp (−0.12 to +0.13) on a 0.74% base. Those light users receive 36% of all impressions.
- **Value.** The test produced about 4,343 extra conversions, which is 30% of the ad group's conversions, or 0.31 extra conversions per 1,000 impressions (0.24 at the CI low end). Ads pay if one conversion is worth more than **3.2 × CPM** (4.2 × CPM conservatively). The data contains no costs, so plug in your own CPM.

## Caveats
- **The subgroup result is exploratory.** Ad count is recorded during the test. If converting makes people browse more and see more ads, the bands are partly an outcome, and that inflates the heavy-user lift. Exposure is balanced between arms, which limits this risk but doesn't remove it. "More ads cause more lift" needs its own randomized test.
- The day pattern (lift weakest on Thursday and Sunday, p_BH 0.02 for the interaction) is exploratory and has no business explanation. Treat it as noise until it replicates. Hour showed no difference (p 0.18). That model also has PSA cells with zero conversions, so its p-value is approximate.
- There are no timestamps, so novelty effects, test duration and early peeking can't be checked. The intended split isn't documented. 96/4 matches the observed split exactly, but an SRM test against an undocumented target proves little.
- Disclosure: the planning query that counted group sizes also printed the raw conversion rates. No test had run, and the plan doesn't depend on them.

## Next step
Run a frequency test among light and moderate users (≤ 33 ads): randomize them 50/50 between current frequency and a reduced one. To detect a 0.1 pp change on their 0.74% base, it needs about 123,000 users per arm. Keep a small PSA holdout running to track the overall lift: 4,750 users (0.8%) are enough for 80% power on the conservative +0.59 pp, against 23,524 now. That cuts the conversions given up in the control group, about 181 in this test.
