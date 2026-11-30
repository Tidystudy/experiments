#!/usr/bin/env bash
# Runs this experiment in a fresh work folder (out/part-proof).
# Not part of the original experiment.
# Needs OpenSSL 3 (ed25519 with "pkeyutl -rawin") and a POSIX shell for R's system().
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$here/../out/part-proof"
PY="${PYTHON:-python3}"

rm -rf "$work"
mkdir -p "$work/proj/data" "$work/pub"
cd "$work"

echo "== mk.R: build 5 files, a proof over all of them, and a published folder with 2"
Rscript "$here/mk.R"

echo
echo "== verify.py: check the published folder"
"$PY" "$here/verify.py" pub

echo
echo "== added check: change the shared data file, then verify again"
cp -r pub pub_changed
echo "51,0" >> pub_changed/sosci.csv
"$PY" "$here/verify.py" pub_changed

echo
echo "== added check: change the proof itself, then verify again"
cp -r pub pub_forged
sed -i 's/Hauptpaper/Nebenpaper/' pub_forged/beleg.json
"$PY" "$here/verify.py" pub_forged || echo "(verify.py stopped with exit code $?)"
