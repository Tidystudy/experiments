#!/usr/bin/env bash
# Runs this experiment in a fresh work folder (out/table-diff).
# Not part of the original experiment.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$here/../out/table-diff"

rm -rf "$work"
mkdir -p "$work/proj"
cp "$here"/*.R "$work/"
cd "$work"

echo "== make_data.R: write a synthetic survey file with 412 cases"
Rscript make_data.R

echo
echo "== test_diff.R: four cases for the table diff in csvdiff.R"
Rscript test_diff.R
