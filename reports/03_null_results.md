# 03 — Two effects we expected, and what the data can and cannot say

*Source: `sql/04_first_delivery_repeat.sql`, `sql/02_cohort_retention.sql`, `notebooks/04_null_candidates.ipynb`. Both hypotheses, tests, alpha (0.05, two-sided) and the ±1.0 pp "smallest effect that matters" were fixed in the approved plan before the outcomes were computed.*

## Decision
Judge promotions like Black Friday on acquisition cost alone: promo-acquired clients are as loyal as any others. Do **not** conclude that late first jobs are harmless to retention. That question is unanswered, so log on-time status for every job from day one.

## Key finding
| Hypothesis | Groups (180-day repeat) | Difference, 95% CI | p (Holm) | Reading |
|---|---|---|---|---|
| H3b: Black Friday clients are less loyal | Nov 2017: 1.81% (n = 7,190) vs Oct + Dec: 1.66% (n = 9,831) | +0.15 pp (−0.24 to +0.56) | 0.46 (0.46) | **No evidence of a difference**; equivalent within ±1 pp (TOST p < 0.001) |
| H3a: A late first delivery lowers repeat | Late: 1.37% (n = 2,548) vs on time: 1.85% (n = 48,118) | −0.48 pp (−0.88 to +0.07) | 0.08 (0.16) | **Not significant, but inconclusive** |

## Evidence
![Both differences with CIs](../notebooks/figures/a3_null_results.png)
- **H3b is a clean null.** The interval is narrow and centred near zero, so a meaningful loyalty gap is ruled out. It is not merely "unproven".
- **H3a shows why "not significant" ≠ "no effect".** The point estimate is a 26% relative drop, and the adjusted odds ratio agrees in direction (0.80, 95% CI 0.57–1.13, p = 0.20). The data rule out a drop larger than about 0.9 pp, but not a drop of a quarter of all repeat business. Detecting a gap that size at 80% power needs about 5,750 late first orders; this sample has 2,548.
- Before testing, the study had 80% power for a 0.75 pp drop and 99% for the 1 pp margin. It was well-powered for big effects, not for the effect that showed up.

## Caveats
- H3b: the per-cohort rates were visible in the descriptive cohort table (report 01) before this test ran. The hypothesis and comparison groups were fixed earlier, in the plan.
- H3a counts only purchases after the first order arrived, within 180 days, for people with a full 180-day follow-up. Repeat purchases are rare (≈2%), which is the root of the low power.
- Three pre-registered tests, Holm-corrected. Nothing else here is a confirmatory claim.

## Next step
On a services marketplace, record promised vs actual time on every job, then re-run H3a once roughly 6,000 late first jobs have accrued. The sample size comes from the power calculation above.
