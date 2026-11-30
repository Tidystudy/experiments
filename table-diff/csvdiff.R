# A content-addressed file store and a CSV diff that separates format changes
# from real value changes.

# SHA-256 of a file, with sha256sum.
sha <- function(f) sub(" .*", "", system2("sha256sum", shQuote(f), stdout = TRUE))

# Copy a file into .logbuch/objects under its hash, as git does, and return the hash.
store <- function(f, root) {
  h <- sha(f)
  d <- file.path(root, ".logbuch", "objects", substr(h, 1, 2))
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  dst <- file.path(d, substring(h, 3))
  if (!file.exists(dst)) file.copy(f, dst)
  h
}

# Path of a stored object.
obj <- function(h, root) file.path(root, ".logbuch", "objects", substr(h, 1, 2), substring(h, 3))

# Read a CSV file with all columns as text.
# The header line decides the format: more ";" than "," means German Excel
# (";" and decimal comma), otherwise "," and decimal point.
# The format is kept in the "fmt" attribute.
read_any <- function(f) {
  first <- readLines(f, n = 1)
  sep <- if (lengths(regmatches(first, gregexpr(";", first))) >
             lengths(regmatches(first, gregexpr(",", first)))) ";" else ","
  dec <- if (sep == ";") "," else "."
  x <- utils::read.csv(f, sep = sep, dec = dec, colClasses = "character", check.names = FALSE)
  attr(x, "fmt") <- c(sep = sep, dec = dec)
  x
}

# Text to number. Text that is not a number becomes NA.
as_num <- function(v, dec)
  suppressWarnings(as.numeric(if (dec == ",") gsub(",", ".", v) else v))

# Compare two CSV files and return a list of the changes found.
# key: the column that identifies a row. If NULL, use the first column that is
# unique in both files and never empty in the old one.
# tol: tolerance for treating two numbers as equal.
csv_diff <- function(old, new, key = NULL, tol = 1e-9) {
  a <- read_any(old)
  b <- read_any(new)
  out <- list()

  # File format and columns.
  if (!identical(attr(a, "fmt"), attr(b, "fmt")))
    out$format <- sprintf(
      "Format geändert: Trenner '%s'->'%s', Dezimal '%s'->'%s'",
      attr(a, "fmt")["sep"], attr(b, "fmt")["sep"],
      attr(a, "fmt")["dec"], attr(b, "fmt")["dec"]
    )
  out$cols_removed <- setdiff(names(a), names(b))
  out$cols_added <- setdiff(names(b), names(a))
  common <- intersect(names(a), names(b))
  if (!identical(names(a)[names(a) %in% common], names(b)[names(b) %in% common]))
    out$col_order <- "Spaltenreihenfolge geändert"

  # Find a key column if none was given.
  if (is.null(key))
    key <- Filter(
      function(k) !anyDuplicated(a[[k]]) && !anyDuplicated(b[[k]]) && all(nzchar(a[[k]])),
      common
    )[1]

  # Without a key, only whole rows can be compared.
  # Each row becomes one string, with cells joined by the unit separator.
  if (is.na(key) || is.null(key)) {
    ra <- do.call(paste, c(a[common], sep = "\x1f"))
    rb <- do.call(paste, c(b[common], sep = "\x1f"))
    out$no_key <- "Keine eindeutige Schlüsselspalte: nur ganze Zeilen vergleichbar"
    out$rows_only_old <- sum(!ra %in% rb)
    out$rows_only_new <- sum(!rb %in% ra)
    if (!out$rows_only_old && !out$rows_only_new && !identical(ra, rb))
      out$reordered <- "Nur Reihenfolge geändert"
    return(out)
  }

  # Rows removed, added, or moved, matched by key.
  out$key <- key
  out$rows_removed <- setdiff(a[[key]], b[[key]])
  out$rows_added <- setdiff(b[[key]], a[[key]])
  ids <- intersect(a[[key]], b[[key]])
  ia <- match(ids, a[[key]])
  ib <- match(ids, b[[key]])
  if (!identical(ia, ib) && !length(out$rows_removed) && !length(out$rows_added))
    out$reordered <- "Zeilen umsortiert"

  # Compare cells of rows that are in both files, one column at a time.
  # Different text that is the same number within tol counts as a format-only change.
  ch <- list()
  fmt_only <- list()
  for (cn in setdiff(common, key)) {
    va <- a[[cn]][ia]
    vb <- b[[cn]][ib]
    diff <- va != vb
    if (!any(diff)) next
    na <- as_num(va, attr(a, "fmt")["dec"])
    nb <- as_num(vb, attr(b, "fmt")["dec"])
    numeq <- !is.na(na) & !is.na(nb) & abs(na - nb) <= tol * pmax(1, abs(na))
    real <- diff & !numeq
    if (any(diff & numeq)) fmt_only[[cn]] <- sum(diff & numeq)
    if (any(real)) ch[[cn]] <- data.frame(id = ids[real], alt = va[real], neu = vb[real])
  }

  out$value_changes <- ch
  out$format_only_changes <- fmt_only
  out
}
