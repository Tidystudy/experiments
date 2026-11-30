# RFC 3161 TimeStampReq for beleg.json, built from DER tag-length-value parts.

# DER length: below 128 one byte; otherwise 0x80 + number of length bytes,
# then the length in big-endian bytes without leading zeros.
der_len <- function(n) if (n < 128) as.raw(n) else {
  b <- as.raw(rev(
    as.integer(intToBits(n)) |> matrix(8) |> apply(2, function(x) sum(x * 2^(0:7)))
  ))
  b <- b[cumsum(b != 0) > 0]
  c(as.raw(0x80 + length(b)), b)
}

# One DER element: tag, length, value.
tlv <- function(tag, val) c(as.raw(tag), der_len(length(val)), val)

# Hex string to raw bytes.
hexraw <- function(h) as.raw(strtoi(substring(h, seq(1, nchar(h), 2), seq(2, nchar(h), 2)), 16))

# SHA-256 of the proof file.
h <- sub(" .*", "", system2("sha256sum", "beleg.json", stdout = TRUE))

# Build the request from the inside out.
# AlgorithmIdentifier: SHA-256 OID and NULL parameters.
sha256_oid <- hexraw("608648016503040201")
algid <- tlv(0x30, c(tlv(0x06, sha256_oid), as.raw(c(0x05, 0x00))))

# MessageImprint: algorithm and hash.
imprint <- tlv(0x30, c(algid, tlv(0x04, hexraw(h))))

# Nonce: 8-byte INTEGER. The first byte 0x01 keeps it positive and 8 bytes long.
nonce <- tlv(0x02, c(as.raw(0x01), as.raw(sample(0:255, 7, TRUE))))

# TimeStampReq: version 1, imprint, nonce, and certReq TRUE.
req <- tlv(0x30, c(tlv(0x02, as.raw(1)), imprint, nonce, as.raw(c(0x01, 0x01, 0xff))))

writeBin(req, "beleg.tsq")
cat("TimeStampReq bytes:", length(req), "\n")
