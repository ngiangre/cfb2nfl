# One-time conversion to the F26 slice 6 assessment fact (decision 0068):
# build data/fact_assessment.parquet from the published source tables. No
# CFBD calls; run before a track-mode tar_make() so the *_file target finds
# its file.
#
#   Rscript data-raw/convert-slice6.R

pkgload::load_all(quiet = TRUE)

fact_assessment <- build_fact_assessment(
  arrow::open_dataset("data/recruiting.parquet"),
  arrow::open_dataset("data/combine.parquet"),
  arrow::open_dataset("data/picks.parquet")
)

# The contract is the gate: nothing is written until it passes.
result <- contract_fact_assessment(
  fact_assessment,
  arrow::open_dataset("data/recruiting.parquet"),
  arrow::open_dataset("data/combine.parquet"),
  arrow::open_dataset("data/picks.parquet"),
  stop_on_fail = FALSE
)
if (!pointblank::all_passed(result)) {
  stop("fact_assessment failed its contract")
}

arrow::write_parquet(fact_assessment, "data/fact_assessment.parquet")
cat(sprintf(
  "wrote data/fact_assessment.parquet (%d rows)\n",
  nrow(fact_assessment)
))
