#!/usr/bin/env bash
# Runs this experiment in a fresh work folder (out/compare-fetches).
# Not part of the original experiment.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$here/../out/compare-fetches"
PY="${PYTHON:-python3}"

rm -rf "$work"
mkdir -p "$work/exports" "$work/stress"
cd "$here"

echo "== make_exports.py: write synthetic fetches in several forms"
"$PY" make_exports.py "$work/exports"

for second in abruf2_json.json abruf2_dekomma_cp1252.tsv abruf2_dekomma_utf16_nfd.tsv abruf3_manipuliert.json; do
  echo
  echo "== fallgleich.py: abruf1_limesurvey.csv against $second"
  "$PY" fallgleich.py "$work/exports/abruf1_limesurvey.csv" "$work/exports/$second" --offen submitdate
done

echo
echo "== r_roundtrip.R: read the first fetch in R and save it again, naively and carefully"
Rscript r_roundtrip.R "$work/exports/abruf1_limesurvey.csv" "$work/exports"

for second in abruf1_R_naiv.csv abruf1_R_sorgfaeltig.csv; do
  echo
  echo "== fallgleich.py: abruf1_limesurvey.csv against $second"
  "$PY" fallgleich.py "$work/exports/abruf1_limesurvey.csv" "$work/exports/$second" --offen submitdate
done

echo
echo "== stresstest.py: 300 second fetches with form changes only, 300 with one real change"
"$PY" stresstest.py "$work/stress"
