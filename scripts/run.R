# Run the installed spacecyberincidents package.
args <- commandArgs(trailingOnly = TRUE)
mode <- if (length(args)) args[[1L]] else "snapshot"
if (!mode %in% c("snapshot", "full", "update", "reclassify") || length(args) > 3L ||
    (length(args) == 3L && !mode %in% c("update", "reclassify"))) {
  stop("Usage: run.R [snapshot|full|update|reclassify] [results_directory] [new_corpus.rds (update) or saved raw directory (reclassify)]")
}
local_test <- length(args) == 3L && mode == "update"
script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])
root <- dirname(dirname(normalizePath(script, mustWork = TRUE)))
if (!requireNamespace("spacecyberincidents", quietly = TRUE)) stop("Install the package first.")
quarto <- Sys.which("quarto")
if (!nzchar(quarto)) stop("Quarto CLI not found.")
base <- if (length(args) >= 2L) args[[2L]] else file.path(root, "results")
dir.create(base, recursive = TRUE, showWarnings = FALSE)
base <- normalizePath(base, mustWork = TRUE)
source_dir <- file.path(root, "data", "processed")
if (!nzchar(Sys.getenv("SPACECYBER_CACHE"))) Sys.setenv(SPACECYBER_CACHE = file.path(base, "cache"))
if (mode == "reclassify" || local_test) Sys.setenv(SPACECYBER_OFFLINE = "1")
corpus_name <- "corpus_mentions_v1.rds"
normalise_corpus <- function(d) {
  if (!"date_basis" %in% names(d)) d$date_basis <- ifelse(is.na(d$published_date), "unknown",
    ifelse(d$raw_source == "GDELT", "legacy_gdelt_seen_or_url", "legacy_unknown_origin"))
  if (!inherits(d$published_date, "POSIXct")) d$published_date <- as.POSIXct(d$published_date, tz = "UTC")
  d
}
required <- c(corpus_name, "corpus_mentions_v1.csv", "incidents_verified_v1.rds")

# A successful online update is eligible as the next baseline. Test and full runs are not.
baseline <- file.path(source_dir, corpus_name)
if (mode == "update" && !local_test) {
  previous <- list.dirs(base, recursive = FALSE, full.names = TRUE)
  previous <- previous[grepl("^update-[0-9]{8}-", basename(previous))]
  previous <- previous[file.exists(file.path(previous, "RUN_COMPLETE.txt")) &
                         file.exists(file.path(previous, "data", "processed", corpus_name))]
  if (length(previous)) baseline <- file.path(tail(sort(previous), 1L), "data", "processed", corpus_name)
}
run_mode <- if (local_test) "update-test" else mode
run <- tempfile(pattern = paste0(run_mode, "-", format(Sys.time(), "%Y%m%d-%H%M%S"), "-"), tmpdir = base)
if (!dir.create(run)) stop("Cannot create results directory.")
processed <- file.path(run, "data", "processed")
raw <- file.path(run, "data", "raw")
output <- file.path(run, "output")
figures <- file.path(output, "figures")
reports <- file.path(run, "reports")
for (p in c(processed, output, figures, reports)) dir.create(p, recursive = TRUE, showWarnings = FALSE)
message("Mode: ", run_mode, " | Results: ", run)
writeLines(c(paste("mode:", run_mode), paste("started:", Sys.time()),
             paste("package:", utils::packageVersion("spacecyberincidents")),
             if (mode == "update") paste("baseline:", baseline)), file.path(run, "run_info.txt"))
copy_checked <- function(from, to) {
  if (!all(file.exists(from)) || !all(file.copy(from, to, overwrite = FALSE))) stop("Cannot copy input files: ", paste(from, collapse = ", "))
}
check_corpus <- function(d) {
  stopifnot(is.data.frame(d), "source_url" %in% names(d),
            !anyNA(d$source_url), all(nzchar(trimws(d$source_url))), !anyDuplicated(d$source_url))
}
write_corpus <- function(d, path) {
  saveRDS(d, file.path(path, corpus_name))
  readr::write_csv(d, file.path(path, "corpus_mentions_v1.csv"))
  arrow::write_parquet(d, file.path(path, "corpus_mentions_v1.parquet"))
  con <- DBI::dbConnect(RSQLite::SQLite(), file.path(path, "corpus_mentions_v1.sqlite"))
  tryCatch({
    DBI::dbWriteTable(con, "corpus_mentions", as.data.frame(d), overwrite = TRUE)
    stopifnot(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM corpus_mentions")$n[[1L]] == nrow(d))
    stopifnot(identical(DBI::dbGetQuery(con, "PRAGMA integrity_check")[[1L]], "ok"))
  }, finally = DBI::dbDisconnect(con))
}
if (mode == "snapshot") {
  message("1/5: Copying published snapshot (no data collection)")
  copy_checked(file.path(source_dir, required), processed)
  optional <- file.path(source_dir, c("corpus_mentions_v1.sqlite", "corpus_mentions_v1.parquet", "incidents_all_clusters.rds", "publication_review.rds"))
  if (any(file.exists(optional))) copy_checked(optional[file.exists(optional)], processed)
} else if (mode == "reclassify") {
  message("1/5: Reclassifying the published corpus, offline")
  corpus <- normalise_corpus(readRDS(file.path(source_dir, corpus_name)))
  check_corpus(corpus)
  inferred <- getFromNamespace("extract_date_from_url", "spacecyberincidents")(corpus$source_url)
  take_url <- which(is.na(corpus$published_date) & !is.na(inferred) &
    (is.na(corpus$snapshot_date) | as.Date(inferred, tz = "UTC") <= corpus$snapshot_date))
  corpus$published_date[take_url] <- inferred[take_url]
  corpus$date_basis[take_url] <- "url_inferred"
  message("Dates inferred from explicit URL paths: ", length(take_url))
  if (length(args) == 3L) {
    recovered <- normalise_corpus(spacecyberincidents::parse_and_clean(path_in = args[[3L]], path_out = file.path(run, "date_recovery")))
    i <- match(corpus$source_url, recovered$source_url)
    take <- which((is.na(corpus$published_date) | seq_len(nrow(corpus)) %in% take_url) & !is.na(i) & !is.na(recovered$published_date[i]))
    corpus$published_date[take] <- recovered$published_date[i[take]]
    corpus$date_basis[take] <- recovered$date_basis[i[take]]
    message("Dates recovered from saved raw data: ", length(take))
  }
  write_corpus(corpus, processed)
  spacecyberincidents::verify_merge_label(corpus, path_out = processed, fetch_full_text = TRUE)
} else {
  message("1/5: Preparing and classifying corpus")
  if (local_test) {
    corpus <- readRDS(args[[3L]])
  } else {
    spacecyberincidents::collect_osint(path_out = raw)
    corpus <- spacecyberincidents::parse_and_clean(path_in = raw, path_out = processed)
  }
  corpus <- normalise_corpus(corpus)
  check_corpus(corpus)
  if (!nrow(corpus)) stop("Empty new corpus. Check source availability.")
  if (mode == "update") {
    old <- normalise_corpus(readRDS(baseline))
    check_corpus(old)
    stopifnot(setequal(names(old), names(corpus)))
    corpus <- corpus[, names(old)]
    # Preserve old URLs, fill missing dates from the new observation without overwriting known dates.
    i <- match(old$source_url, corpus$source_url)
    take <- which(is.na(old$published_date) & !is.na(i) & !is.na(corpus$published_date[i]))
    old$published_date[take] <- corpus$published_date[i[take]]
    old$date_basis[take] <- corpus$date_basis[i[take]]
    new_urls <- setdiff(corpus$source_url, old$source_url)
    merged <- dplyr::distinct(dplyr::bind_rows(old, corpus), source_url, .keep_all = TRUE)
    stopifnot(all(old$source_url %in% merged$source_url), all(corpus$source_url %in% merged$source_url),
              nrow(merged) == nrow(old) + length(new_urls))
    message("Old: ", nrow(old), " | Collected: ", nrow(corpus), " | New unique: ", length(new_urls), " | Total: ", nrow(merged))
    corpus <- merged
  }
  write_corpus(corpus, processed)
  spacecyberincidents::verify_merge_label(corpus, path_out = processed, fetch_full_text = TRUE)
}
stopifnot(all(file.exists(file.path(processed, required))))
candidates <- readRDS(file.path(processed, "incidents_verified_v1.rds"))
if (!is.data.frame(candidates) || !nrow(candidates)) stop("No candidates to analyse. Review saved publication_review.rds before changing rules.")
message("2/5: Auditing data")
audit <- spacecyberincidents::audit_snapshot(processed_dir = processed)
utils::write.csv(audit$exports, file.path(output, "audit_exports.csv"), row.names = FALSE, fileEncoding = "UTF-8")
utils::write.csv(audit$date_coverage, file.path(output, "audit_dates.csv"), row.names = FALSE, fileEncoding = "UTF-8")
print(audit$exports)
if (any(audit$exports$row_count_status == "mismatch", na.rm = TRUE)) stop("Corpus exports disagree. See audit_exports.csv.")
review_path <- file.path(processed, "publication_review.rds")
if (file.exists(review_path)) {
  review <- readRDS(review_path)
  stopifnot(nrow(review) == nrow(readRDS(file.path(processed, corpus_name))))
  readr::write_csv(review, file.path(output, "publication_review.csv"))
}
all_path <- file.path(processed, "incidents_all_clusters.rds")
if (file.exists(all_path)) readr::write_csv(readRDS(all_path), file.path(output, "all_clusters.csv"))
message("3/5: Exporting candidate database")
spacecyberincidents::export_db(path_in = processed, path_out = output)
message("4/5: Generating four figures")
spacecyberincidents::plot_eda(path_in = processed, path_out = figures)
expected <- c(file.path(output, paste0("space_cyber_db.", c("sqlite", "parquet", "csv"))),
              file.path(figures, c("fig1_timeline.png", "fig2_vectors.png", "fig3_targets.png", "fig4_segments.png")))
if (!all(file.exists(expected)) || any(file.info(expected)$size <= 0)) stop("Missing or empty output files.")
con <- DBI::dbConnect(RSQLite::SQLite(), file.path(output, "space_cyber_db.sqlite"), flags = RSQLite::SQLITE_RO)
sql_n <- tryCatch(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM incidents")$n[[1L]], finally = DBI::dbDisconnect(con))
csv_n <- nrow(readr::read_csv(file.path(output, "space_cyber_db.csv"), show_col_types = FALSE))
parquet_n <- nrow(arrow::read_parquet(file.path(output, "space_cyber_db.parquet")))
stopifnot(all(c(sql_n, csv_n, parquet_n) == nrow(candidates)))
for (f in c("documented_events.csv", "prior_candidate_screen.csv")) {
  from <- file.path(root, "data", "reference", f)
  if (file.exists(from)) copy_checked(from, processed)
}
message("5/5: Rendering Quarto HTML reports")
for (name in c("report", "exec-summary")) {
  qmd <- paste0(name, ".qmd")
  copy_checked(file.path(root, "reports", qmd), reports)
  status <- system2(quarto, c("render", shQuote(file.path(reports, qmd)), "--to", "html"))
  html <- file.path(reports, paste0(name, ".html"))
  if (status != 0L || !file.exists(html) || file.info(html)$size <= 0) stop("Quarto failed: ", qmd)
}
writeLines(c("OK", paste("Candidates:", nrow(candidates)), paste("Completed:", Sys.time())), file.path(run, "RUN_COMPLETE.txt"))
message("SUCCESS: ", run)
