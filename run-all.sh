#!/usr/bin/env bash
# Runs all experiments. Output files go to out/, which Git ignores.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
status=0

echo "################ versions"
R --version | head -n 1
Rscript -e 'message("jsonlite ", packageVersion("jsonlite"))' 2>&1
python3 --version
python3 -c 'import cryptography; print("cryptography", cryptography.__version__)'
openssl version

for name in compare-fetches timestamp-request part-proof table-diff; do
  echo
  echo "################ $name"
  bash "$here/$name/run.sh" || { echo "!! $name stopped with exit code $?"; status=1; }
done
exit $status
