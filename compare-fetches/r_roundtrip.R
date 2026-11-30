# How a researcher would read the fetch into R and save it again.
# Arguments: 1 = fetched CSV file, 2 = output folder.
a <- commandArgs(TRUE)

# Naive: read with defaults and write the result back.
naiv <- read.csv2(a[1], fileEncoding = "UTF-8-BOM", dec = ".")
write.csv(naiv, file.path(a[2], "abruf1_R_naiv.csv"), row.names = FALSE)

# Careful: keep text columns as text, read no value as NA, and keep white space.
sorgf <- read.csv2(
  a[1],
  fileEncoding = "UTF-8-BOM",
  dec = ".",
  colClasses = c(plz = "character", freitext = "character", token = "character"),
  na.strings = character(0),
  strip.white = FALSE
)

# Shuffle the rows and reverse the columns, as an analysis script might.
sorgf <- sorgf[sample(nrow(sorgf)), rev(names(sorgf))]
write.csv(sorgf, file.path(a[2], "abruf1_R_sorgfaeltig.csv"), row.names = FALSE, na = "")
