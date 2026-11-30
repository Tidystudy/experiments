# Simulated survey data, written to proj/survey.csv.
set.seed(1)
n <- 412
d <- data.frame(
  id = sprintf("P%03d", 1:n),
  age = sample(18:70, n, TRUE),
  attention_check = 1L,
  condition = sample(c("A", "B"), n, TRUE)
)

# Rows that a cleaning step should exclude: minors and failed attention checks.
d$age[c(5, 50, 100, 200)] <- c(16, 17, 15, 17)
d$attention_check[c(10, 60, 110, 210, 300)] <- 0L

# Outcome with a small effect of condition B.
d$wellbeing <- round(rnorm(n, 5, 1) + (d$condition == "B") * 0.3, 6)
d$score <- d$wellbeing / 3   # long floats
utils::write.csv(d, "proj/survey.csv", row.names = FALSE)
