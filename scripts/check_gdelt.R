# Small network smoke test. Does not change the published corpus.
out <- Sys.getenv("SPACECYBER_GDELT_TEST", "/results/gdelt-check")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
patterns <- spacecyberincidents::SPACE_CYBER_PATTERNS[c(1L, 3L, 9L)]
d <- spacecyberincidents::collect_gdelt(patterns = patterns, max_records = 30, path_out = out)
readr::write_csv(d, file.path(out, "gdelt_sample.csv"))
cat("Returned URLs:", nrow(d), "\n")
if (!nrow(d)) stop("No GDELT results: inspect HTTP and API diagnostics; no corpus modified.")
print(table(d$query))
print(utils::head(d[, c("title", "url")], 15L))
cat("GDELT SAMPLE SAVED; relevance still needs review.\n")
