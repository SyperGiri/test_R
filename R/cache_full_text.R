
cached_full_text <- function(urls) {
  cache_dir <- Sys.getenv("SPACECYBER_CACHE")

  offline <- Sys.getenv("SPACECYBER_OFFLINE") == "1"
  if (!nzchar(cache_dir)) {
    if (offline) return(rep(NA_character_, length(urls)))
    return(extract_full_text_with_progress(urls))
  }

  dir.create(cache_dir, recursive = TRUE,
             showWarnings = FALSE)

  path <- file.path(cache_dir, "full_text_cache.rds")

  cache <- if (file.exists(path)) {
    readRDS(path)
  } else {
    structure(character(), names = character())
  }

  stopifnot(is.character(cache), !anyDuplicated(names(cache)))
  urls <- as.character(urls)
  valid <- !is.na(urls) & nzchar(urls)
  missing <- setdiff(unique(urls[valid]), names(cache))

  cat("Cached URLs:", sum(urls[valid] %in% names(cache)), "\n")
  cat("Missing URLs:", length(missing), "\n")

  if (!offline && length(missing) > 0) {
    for (i in seq(1, length(missing), by = 50)) {
      batch <- missing[i:min(i + 49, length(missing))]
      texts <- extract_full_text_with_progress(batch)

      ok <- !is.na(texts) & nzchar(texts)
      cache[batch[ok]] <- texts[ok]

      saveRDS(cache, paste0(path, ".tmp"))
      if (!file.rename(paste0(path, ".tmp"), path)) {
        stop("Cannot save cache")
      }
    }
  }

  result <- rep(NA_character_, length(urls))
  result[valid] <- unname(cache[urls[valid]])
  result
}
