# Import the saved GDELT test without contacting the network.
root <- "/opt/project"
Sys.setenv(SPACECYBER_OFFLINE = "1", SPACECYBER_CACHE = "/results/cache")
s <- readr::read_csv(file.path(root, "data/reference/gdelt_sample.csv"), show_col_types = FALSE, col_types = readr::cols(.default = readr::col_character()))
stopifnot(nrow(s) > 0L, !anyNA(s$url), !anyDuplicated(s$url))
raw <- tempfile("saved-gdelt-")
dir.create(file.path(raw, "gdelt"), recursive = TRUE)
saveRDS(s, file.path(raw, "gdelt", "sample.rds"))
clean <- tempfile("clean-gdelt-")
new <- spacecyberincidents::parse_and_clean(path_in = raw, path_out = clean)
old <- readRDS(file.path(root, "data/processed/corpus_mentions_v1.rds"))
stopifnot(setequal(new$source_url, trimws(s$url)))
expected <- length(union(old$source_url, new$source_url))
message("EXPECTED CORPUS: ", expected, " | Added URLs: ", length(setdiff(new$source_url, old$source_url)))
base <- commandArgs(trailingOnly = TRUE)[1L]
stopifnot(!is.na(base), nzchar(base))
status <- system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", shQuote(file.path(root, "scripts/run.R")), "update", shQuote(base), shQuote(file.path(clean, "corpus_mentions_v1.rds"))))
if (status != 0L) stop("Offline update failed. Original corpus unchanged.")
completed <- list.dirs(base, recursive = FALSE, full.names = TRUE)
completed <- completed[file.exists(file.path(completed, "RUN_COMPLETE.txt"))]
stopifnot(length(completed) == 1L)
actual <- readRDS(file.path(completed, "data/processed/corpus_mentions_v1.rds"))
stopifnot(nrow(actual) == expected, all(old$source_url %in% actual$source_url))
cat("FINAL CORPUS CHECK PASSED:", nrow(actual), "\n")
