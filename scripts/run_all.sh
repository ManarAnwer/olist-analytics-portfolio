#!/usr/bin/env bash
# Rebuild and execute every analysis notebook from its .py source.
# Run from the project root after `python scripts/load_data.py`.
set -euo pipefail
cd "$(dirname "$0")/../notebooks"
for nb in 02_cohort_retention 03_late_delivery_reviews 04_null_candidates 05_naive_vs_correct 06_ab_test; do
  echo "== $nb"
  python ../scripts/build_notebook.py "$nb.py" "$nb.ipynb" .
done
echo "All notebooks executed. Figures are in notebooks/figures/."
