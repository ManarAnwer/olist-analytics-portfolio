# 02 — Do late deliveries lower ratings?

*Source: `sql/03_late_delivery_reviews.sql`, `notebooks/03_late_delivery_reviews.ipynb`. 95,560 delivered orders with a review, Jan 2017 – Aug 2018. Late = delivered on a later calendar day than promised (6,378 late, 89,182 on time).*

## Decision
Treat the promised time as a quality KPI: alert the client with a new ETA the moment a job passes its promised time. Most of the rating damage happens while the client is still waiting.

## Key finding
Late orders score **2.02 stars lower** on a 1–5 scale (2.27 vs 4.29; 95% CI −2.06 to −1.98). **62% of late orders get 1–2 stars against 9% of on-time ones** (6.8× as often; 95% CI 6.6×–6.9×). Mann-Whitney p < 10⁻³⁰⁰, Cliff's delta −0.64 (large). H0 was stated before testing and is rejected, also after Holm correction across the three pre-registered tests.

## Evidence
![Low ratings by lateness](../notebooks/figures/a2_low_scores_by_lateness.png)
- **Dose-response:** 1–2 star share rises from 10% (0–7 days early) to 32% (1–3 days late), 68% (4–7 days) and 80% (8–14 days).
- **Not explained by confounders:** adjusting for state, category, order value, month, items and sellers barely moves it (−1.97 stars, 95% CI −2.01 to −1.93; odds of 1–2 stars ×16.4).
- **74.5% of late orders were rated before they arrived** (vs 0.2% of on-time orders). The survey goes out around the promised date, so most "late" ratings are from clients still waiting. Among reviews written after delivery, late still costs **0.75 stars** (adjusted, 95% CI −0.83 to −0.68).

## Caveats
- Observational: lateness is not randomly assigned. Remaining confounders could include seller quality and product condition, which also correlate with delays.
- Ratings written after delivery are a selected group (mostly 1–7 days late), so the 0.75-star figure applies to mild delays only.
- Products shipped by carriers, not services delivered in person.

## Next step
A/B test the late-job alert (alert + new ETA vs nothing) with the 1–2 star share on late jobs as the primary metric. Also send rating requests only after a job is marked complete, so ratings measure the job rather than the wait.
