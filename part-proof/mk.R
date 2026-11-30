# R side: a project with 5 files. The proof names only 2 of them;
# the rest appear only as salted leaves under one root hash.

# Write four random data files and one analysis script.
set.seed(4)
for (f in c("data/sosci.csv", "data/movisens.csv", "data/oura.csv", "data/link.csv"))
  write.csv(data.frame(id = 1:50, v = rnorm(50)), file.path("proj", f), row.names = FALSE)
writeLines("m <- lm(v ~ id, read.csv('data/sosci.csv'))", "proj/analysis.R")

# SHA-256 of a file, and of a string, with the openssl CLI.
sha <- function(f) sub(".*= ", "", system2("openssl", c("dgst", "-sha256", f), stdout = TRUE))
shas <- function(s) {
  t <- tempfile()
  writeBin(charToRaw(s), t)
  sha(t)
}

# Give each file a random 16-byte salt, in hex.
fs <- sort(list.files("proj", recursive = TRUE))
salt <- vapply(
  fs,
  function(f) paste(sprintf("%02x", sample(0:255, 16, TRUE)), collapse = ""),
  ""
)

# Each leaf hashes "salt|path|file hash". The root hashes all leaves joined in order.
leaf <- vapply(
  fs,
  function(f) shas(paste(salt[[f]], f, sha(file.path("proj", f)), sep = "|")),
  ""
)
root <- shas(paste(leaf, collapse = ""))   # flat list instead of a tree: enough for <1000 files

# The proof lists all leaves and opens the selected files:
# path, file hash, salt, and the row count for CSV files.
sel <- c("analysis.R", "data/sosci.csv")
beleg <- list(
  typ = "tidystudy-beleg/0",
  paper = "Hauptpaper",
  wurzel = root,
  blaetter = unname(leaf),
  offen = lapply(sel, function(f) list(
    pfad = f,
    sha256 = sha(file.path("proj", f)),
    salz = salt[[f]],
    zeilen = if (grepl("csv$", f)) nrow(read.csv(file.path("proj", f))) else NA
  ))
)
writeLines(jsonlite::toJSON(beleg, auto_unbox = TRUE), "pub/beleg.json")

# Create an Ed25519 key, publish the public key, and sign the proof.
system("openssl genpkey -algorithm ed25519 -out key.pem 2>/dev/null; openssl pkey -in key.pem -pubout -out pub/pub.pem; openssl pkeyutl -sign -inkey key.pem -rawin -in pub/beleg.json -out pub/beleg.sig")

# Publish the opened files next to the proof.
file.copy(file.path("proj", sel), "pub")
cat("Beleg:", file.size("pub/beleg.json"), "Bytes; veroeffentlicht:", list.files("pub"), "\n")
