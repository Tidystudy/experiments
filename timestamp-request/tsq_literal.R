# RFC 3161 TimeStampReq in base R without packages.
# The hash comes from the openssl CLI, because base R 4.3 has no SHA-256.

# SHA-256 of blob.bin, as 32 raw bytes.
h <- sub(".*= ", "", system2("openssl", c("dgst", "-sha256", "blob.bin"), stdout = TRUE))
hb <- as.raw(strtoi(substring(h, seq(1, 63, 2), seq(2, 64, 2)), 16))

# The DER request as fixed bytes around the hash. The lengths are fixed
# because a SHA-256 hash is always 32 bytes.
der <- c(
  as.raw(c(
    0x30, 0x39,                    # TimeStampReq: SEQUENCE, 57 bytes
    0x02, 0x01, 0x01,              # version: INTEGER 1
    0x30, 0x31,                    # messageImprint: SEQUENCE, 49 bytes
    0x30, 0x0d,                    # hashAlgorithm: SEQUENCE, 13 bytes
    0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01,  # OID of SHA-256
    0x05, 0x00,                    # parameters: NULL
    0x04, 0x20                     # hashedMessage: OCTET STRING, 32 bytes
  )),
  hb,
  as.raw(c(0x01, 0x01, 0xff))      # certReq: BOOLEAN TRUE
)
writeBin(der, "r.tsq")

# Compare with the request from openssl ts -query.
cat(
  "Base-R-TSQ identisch mit openssl ts -query:",
  identical(der, readBin("ossl.tsq", "raw", 1000)),
  "\n"
)

# Sending the request needs a POST. Base R can only send GET, so check for curl.
cat(
  "curl-Paket da:", requireNamespace("curl", quietly = TRUE),
  "| POST in Base R (download.file) moeglich: nein, nur GET\n"
)
