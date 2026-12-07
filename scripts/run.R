# Launch the installed package, never source its implementation files.
args <- commandArgs(trailingOnly = TRUE)
mode <- if (length(args) >= 1L) args[[1L]] else "snapshot"
if (!mode %in% c("snapshot", "full") || length(args) > 2L) {
  stop("Usage: Rscript scripts/run.R [snapshot|full] [results_directory]", call. = FALSE)
}
script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1L])
root <- dirname(dirname(normalizePath(script, mustWork = TRUE)))
if (!requireNamespace("spacecyberincidents", quietly = TRUE)) {
  stop("Install the spacecyberincidents package first (see README.md).", call. = FALSE)
}
quarto <- Sys.which("quarto")
if (!nzchar(quarto)) stop("Quarto CLI not found. See README.md.", call. = FALSE)
base <- if (length(args) == 2L) args[[2L]] else file.path(root, "results")
dir.create(base, recursive = TRUE, showWarnings = FALSE)
base <- normalizePath(base, mustWork = TRUE)
run <- tempfile(pattern = paste0(mode, "-", format(Sys.time(), "%Y%m%d-%H%M%S"), "-"), tmpdir = base)
if (!dir.create(run)) stop("Cannot create results directory: ", run)
processed <- file.path(run, "data", "processed")
raw <- file.path(run, "data", "raw")
output <- file.path(run, "output")
figures <- file.path(output, "figures")
reports <- file.path(run, "reports")
for (p in c(processed, output, figures, reports)) dir.create(p, recursive = TRUE, showWarnings = FALSE)
message("Mode: ", mode, " | Results: ", run)
writeLines(c(paste("mode:", mode), paste("started:", Sys.time()),
             paste("package:", utils::packageVersion("spacecyberincidents"))), file.path(run, "run_info.txt"))
copy_checked <- function(from, to) {
  if (!all(file.exists(from)) || !all(file.copy(from, to, overwrite = FALSE))) {
    stop("Cannot copy input files: ", paste(from, collapse = ", "), call. = FALSE)
  }
}
required <- c("corpus_mentions_v1.rds", "corpus_mentions_v1.csv", "incidents_verified_v1.rds")
if (mode == "snapshot") {
  message("1/5: Copying published snapshot (no data collection)")
  src <- file.path(root, "data", "processed")
  copy_checked(file.path(src, required), processed)
  optional <- file.path(src, c("corpus_mentions_v1.sqlite", "corpus_mentions_v1.parquet", "incidents_all_clusters.rds"))
  optional <- optional[file.exists(optional)]
  if (length(optional)) copy_checked(optional, processed)
} else {
  message("1/5: Collecting, cleaning and classifying new OSINT data")
  spacecyberincidents::collect_osint(path_out = raw)
  corpus <- spacecyberincidents::parse_and_clean(path_in = raw, path_out = processed)
  if (!nrow(corpus)) stop("Empty corpus. Check the source availability.")
  spacecyberincidents::verify_merge_label(corpus, path_out = processed)
}
stopifnot(all(file.exists(file.path(processed, required))))
candidates <- readRDS(file.path(processed, "incidents_verified_v1.rds"))
if (!is.data.frame(candidates) || !nrow(candidates)) stop("No candidates to analyse.")
message("2/5: Auditing data")
audit <- spacecyberincidents::audit_snapshot(processed_dir = processed)
utils::write.csv(audit$exports, file.path(output, "audit_exports.csv"), row.names = FALSE, fileEncoding = "UTF-8")
utils::write.csv(audit$date_coverage, file.path(output, "audit_dates.csv"), row.names = FALSE, fileEncoding = "UTF-8")
print(audit$exports)
if (any(audit$exports$row_count_status == "mismatch", na.rm = TRUE)) warning("Corpus export row counts differ. See audit_exports.csv.")
message("3/5: Exporting candidate database")
spacecyberincidents::export_db(path_in = processed, path_out = output)
message("4/5: Generating four figures")
spacecyberincidents::plot_eda(path_in = processed, path_out = figures)
expected <- c(file.path(output, paste0("space_cyber_db.", c("sqlite", "parquet", "csv"))),
              file.path(figures, c("fig1_timeline.png", "fig2_vectors.png", "fig3_targets.png", "fig4_segments.png")))
if (!all(file.exists(expected)) || any(file.info(expected)$size <= 0)) stop("Expected exports or figures are missing or empty.")
# Verify the candidate exports, independently of the historical corpus SQLite.
con <- DBI::dbConnect(RSQLite::SQLite(), file.path(output, "space_cyber_db.sqlite"), flags = RSQLite::SQLITE_RO)
sql_n <- tryCatch(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM incidents")$n[[1L]], finally = DBI::dbDisconnect(con))
csv_n <- nrow(readr::read_csv(file.path(output, "space_cyber_db.csv"), show_col_types = FALSE))
parquet_n <- nrow(arrow::read_parquet(file.path(output, "space_cyber_db.parquet")))
stopifnot(all(c(sql_n, csv_n, parquet_n) == nrow(candidates)))
message("5/5: Rendering Quarto HTML reports")
for (name in c("report", "exec-summary")) {
  qmd <- paste0(name, ".qmd")
  copy_checked(file.path(root, "reports", qmd), reports)
  status <- system2(quarto, c("render", shQuote(file.path(reports, qmd)), "--to", "html"))
  if (status != 0L || !file.exists(file.path(reports, paste0(name, ".html")))) stop("Quarto failed: ", qmd)
}
writeLines(c("OK", paste("Candidates:", nrow(candidates)), paste("Completed:", Sys.time())), file.path(run, "RUN_COMPLETE.txt"))
message("SUCCESS: ", run)
