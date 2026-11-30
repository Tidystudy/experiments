# Run csv_diff on typical edits of proj/survey.csv and print the results.
source("csvdiff.R")
root <- "proj"

# Store the original and read it as text.
h0 <- store("proj/survey.csv", root)
orig <- utils::read.csv("proj/survey.csv", colClasses = "character", check.names = FALSE)

# Print only the parts of a diff that are not empty.
show <- function(lbl, d) {
  cat("\n###", lbl, "\n")
  str(Filter(length, d), give.attr = FALSE, vec.len = 3)
}

# Case 1: Excel-like edit. German Excel saves with ';' and decimal comma.
# The edit fixes one age, deletes 2 rows, and adds 1.
x <- orig
x$age[x$id == "P005"] <- "19"
x <- x[!x$id %in% c("P007", "P008"), ]
x <- rbind(x, data.frame(
  id = "P999", age = "33", attention_check = "1", condition = "A", wellbeing = "5", score = "1.6"
))
x$wellbeing <- gsub(".", ",", x$wellbeing, fixed = TRUE)
x$score <- gsub(".", ",", x$score, fixed = TRUE)
x$score <- sub("^(-?[0-9]+,[0-9]{0,9}).*", "\\1", x$score)   # Excel shows/saves fewer digits
utils::write.table(x, "proj/survey_excel.csv", sep = ";", row.names = FALSE, quote = FALSE)
d <- csv_diff(obj(h0, root), "proj/survey_excel.csv")
d$value_changes <- lapply(d$value_changes, head, 3)   # at most 3 changes per column
show("Excel edit", d)

# Case 2: rows and columns reordered, no value changed.
y <- orig[sample(nrow(orig)), rev(names(orig))]
utils::write.csv(y, "proj/survey_shuffled.csv", row.names = FALSE)
show("reordered rows+cols, with key", csv_diff(obj(h0, root), "proj/survey_shuffled.csv"))

# Case 3: the same without the id column, plus one changed value.
z <- orig[sample(nrow(orig)), -1]
z$age[1] <- "99"
utils::write.csv(z, "proj/survey_noid.csv", row.names = FALSE)
o2 <- orig[, -1]
utils::write.csv(o2, "proj/survey_noid_old.csv", row.names = FALSE)
show(
  "no id column, shuffled + 1 value changed",
  csv_diff("proj/survey_noid_old.csv", "proj/survey_noid.csv")
)

# Case 4: float round trip. R writes 15 significant digits.
v <- 1 / 3 * 7
tf <- tempfile(fileext = ".csv")
utils::write.csv(data.frame(v = v), tf, row.names = FALSE)
back <- utils::read.csv(tf)$v
cat(
  "\nfloat: text in file =", readLines(tf)[2],
  "| identical after round trip:", identical(v, back),
  "| diff:", v - back, "\n"
)

# Read and write the unchanged data again, then compare the file hashes.
cat("sha256 of re-written unchanged data identical?", {
  utils::write.csv(utils::read.csv("proj/survey.csv"), tf, row.names = FALSE)
  sha(tf) == sha("proj/survey.csv")
}, "\n")
