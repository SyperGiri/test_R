# Offline diagnostic only; does not change project data.
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[1] else "/results"
audit <- file.path(root, "quality-check", "classification_audit.csv")
cache_path <- file.path(root, "cache", "full_text_cache.rds")
stopifnot(file.exists(audit), file.exists(cache_path))
d <- readr::read_csv(audit, show_col_types = FALSE)
cache <- readRDS(cache_path)
stopifnot(is.character(cache), !is.null(names(cache)))
stopifnot(!anyDuplicated(d$source_url), !anyNA(d$source_url))
keep <- d$relevance == "CANDIDATE" |
  (d$relevance == "REVIEW" & d$event_kind != "CONTEXT_ONLY") |
  d$old_candidate
r <- d[which(keep), ]
space <- getFromNamespace("space_signal", "spacecyberincidents")
cyber <- getFromNamespace("cyber_signal", "spacecyberincidents")
match_rule <- function(x, p) stringr::str_detect(x, stringr::regex(p, ignore_case = TRUE))
clean <- function(x) if (is.na(x)) "" else x
pick <- function(x) {
  if (!length(x)) return(NA_character_)
  stringr::str_trunc(stringr::str_squish(x[1]), 240)
}
extract <- function(url, title, description) {
  text <- unname(cache[url])
  if (!length(text) || is.na(text)) text <- ""
  short <- paste(clean(title), clean(description))
  sentences <- unlist(strsplit(text, "(?<=[.!?;])\\s+", perl = TRUE))
  parts <- c(short, sentences)
  a <- match_rule(parts, space)
  b <- match_rule(parts, cyber)
  data.frame(
    cache_found = nzchar(text),
    evidence_both = pick(parts[which(a & b)]),
    evidence_space = pick(parts[which(a)]),
    evidence_cyber = pick(parts[which(b)]),
    stringsAsFactors = FALSE
  )
}
e <- dplyr::bind_rows(lapply(seq_len(nrow(r)), function(i) {
  extract(r$source_url[i], r$title[i], r$description[i])
}))
r <- dplyr::bind_cols(r, e)
r <- r[, c("source_url", "raw_source", "title", "relevance", "event_kind",
           "old_candidate", "evidence_basis", "review_reason", "target",
           "vector", "segment", "cache_found", "evidence_both",
           "evidence_space", "evidence_cyber")]
out <- file.path(root, "quality-check", "evidence_audit.csv")
readr::write_csv(r, out)
print(table(r$relevance, r$cache_found))
cat("Rows:", nrow(r), "\n")
cat("Saved:", out, "\n")
