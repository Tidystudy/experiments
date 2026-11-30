#!/usr/bin/env bash
# Runs this experiment in a fresh work folder (out/timestamp-request).
# Not part of the original experiment.
# The keys and certificates are made here for one run. They are test material
# and must not be used for anything else.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$here/../out/timestamp-request"

rm -rf "$work"
mkdir -p "$work"
cp "$here"/*.R "$here/tsa.cnf" "$work/"
cd "$work"

echo "== input files (synthetic)"
printf 'Tidystudy experiment, synthetic content\n' > blob.bin
printf '{"typ":"synthetic"}\n' > beleg.json

echo
echo "== openssl: reference request for blob.bin"
openssl ts -query -data blob.bin -sha256 -no_nonce -cert -out ossl.tsq

echo
echo "== tsq_literal.R: the same request from fixed bytes in base R"
Rscript tsq_literal.R

echo
echo "== tsq_tlv.R: a request for beleg.json, built field by field in base R, with a nonce"
Rscript tsq_tlv.R
echo "-- openssl reads the request:"
openssl ts -query -in beleg.tsq -text
echo "-- SHA-256 of beleg.json for comparison:"
sha256sum beleg.json

echo
echo "== added check: a local test timestamp authority (tsa.cnf) answers both requests"
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt \
  -subj "/CN=Throwaway test CA" -days 2 2>/dev/null
openssl req -newkey rsa:2048 -nodes -keyout tsa.key -out tsa.csr \
  -subj "/CN=Throwaway test TSA" 2>/dev/null
printf 'keyUsage=critical,digitalSignature\nextendedKeyUsage=critical,timeStamping\n' > ext.cnf
openssl x509 -req -in tsa.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
  -out tsa.crt -days 2 -extfile ext.cnf 2>/dev/null
echo 01 > serial

# OpenSSL 3.0 prints "no value" lines for optional settings that tsa.cnf does
# not set. They go to a file and are shown only if the command fails.
openssl ts -reply -config tsa.cnf -queryfile r.tsq -out r.tsr 2> reply.err \
  || { cat reply.err; exit 1; }
echo "-- token for the request from tsq_literal.R:"
openssl ts -verify -data blob.bin -in r.tsr -CAfile ca.crt

openssl ts -reply -config tsa.cnf -queryfile beleg.tsq -out beleg.tsr 2> reply.err \
  || { cat reply.err; exit 1; }
echo "-- token for the request from tsq_tlv.R:"
openssl ts -verify -queryfile beleg.tsq -in beleg.tsr -CAfile ca.crt
