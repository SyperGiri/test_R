# Offline synthetic regression tests. No web requests or project data changes.
library(spacecyberincidents)
Sys.setenv(SPACECYBER_OFFLINE = "1")
parse_date <- getFromNamespace("parse_date_robust", "spacecyberincidents")
url_date <- getFromNamespace("extract_date_from_url", "spacecyberincidents")
d <- parse_date(c("2026-12-07", "Mon, 07 Dec 2026 10:00:00 GMT", "20261207T100000Z", "2026-12-07T10:00:00Z", "12/07/2026", NA))
stopifnot(all(as.Date(d[1:4], tz = "UTC") == as.Date("2026-12-07")), all(is.na(d[5:6])))
stopifnot(is.na(url_date("https://example.test/article/20261207")), !is.na(url_date("https://example.test/2026/12/07/article")))
titles <- c("Starlink satellite terminals hit by ransomware", "JetBrains vulnerability disclosed", "NASA announces a conference", "Report on climate risk and a server", "GPS spoofing affects aircraft", "Spacecraft collision with debris", "Starlink satellite terminals hit by ransomware", "NASA cybersecurity workshop")
corpus <- data.frame(title = titles, description = "", source_url = paste0("https://site", seq_along(titles), ".test/a"), raw_source = "RSS", source_type = "test", title_hash = c("a", "b", "c", "d", "e", "f", "a", "h"), published_date = as.POSIXct(c(rep("2026-12-07", 4), NA, rep("2026-12-07", 3)), tz = "UTC"))
out <- tempfile(); dir.create(out)
a <- verify_merge_label(corpus, path_out = out, fetch_full_text = FALSE)
r <- a$publication_review
stopifnot(nrow(r) == 8L, sum(a$all_clusters$n_mentions) == 8L,
          identical(r$relevance, c("CANDIDATE", "REVIEW", "REVIEW", "OUT_OF_SCOPE", "CANDIDATE", "OUT_OF_SCOPE", "CANDIDATE", "REVIEW")),
          nrow(a$verified) == 2L, any(is.na(a$verified$year_month)),
          all(a$all_clusters$n_mentions[a$all_clusters$needs_review] == 1L),
          all(a$verified$confidence %in% c("LOW", "MEDIUM", "HIGH")))
cat("QUALITY TEST PASSED\n")
