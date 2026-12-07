# ============================================================================
# R/03_verify_merge_label.R
# Комбинированная верификация + категории целей (v15)
# ============================================================================

#' @importFrom dplyr filter mutate bind_rows distinct count summarise
#'   arrange group_by n n_distinct first case_when if_else coalesce
#'   select
#' @importFrom tibble tibble
#' @importFrom purrr map_chr map2_chr
#' @importFrom stringr str_detect str_extract_all str_to_upper str_to_lower
#'   str_length str_c str_squish regex
#' @importFrom lubridate years
#' @importFrom httr2 request req_headers req_timeout req_perform req_error
#'   resp_status resp_body_html
#' @importFrom rvest html_elements html_text2
#' @importFrom readr write_rds
#' @importFrom cli cli_h1 cli_h2 cli_alert_info cli_alert_warning
#'   cli_alert_success
#' @keywords internal
"_PACKAGE"

# --------------------------------------------------------------------------
# 0. Константы пакета (экспортируются)
# --------------------------------------------------------------------------

#' Паттерны шумовых упоминаний для фильтрации
#'
#' Вектор регулярных выражений для удаления нерелевантных записей.
#'
#' @format Character vector.
#' @export
#' @examples
#' length(spacecyberincidents::NOISE_PATTERNS)
NOISE_PATTERNS <- c(
  "drone", "uav", "quadcopter", "wingcopter",
  "robot", "armed robot", "battlebot",
  "report.*released", "report.*publish", "white paper",
  "proposal", "budget", "funding.*propos",
  "conference", "summit", "event.*announc",
  "job opening", "career opportunity", "hiring",
  "product launch", "new feature", "update available"
)

#' Словарь целей (targets) для классификации
#'
#' Вектор названий компаний, систем, организаций и общих терминов.
#'
#' @format Character vector.
#' @export
#' @examples
#' length(spacecyberincidents::TARGETS_DICT)
TARGETS_DICT <- c(
  "Viasat", "Starlink", "Iridium", "Inmarsat", "Intelsat", "SES", "OneWeb",
  "GPS", "GLONASS", "Galileo", "BeiDou", "GNSS",
  "SpaceX", "Thales", "Airbus", "Boeing", "Lockheed", "Northrop",
  "NASA", "Roscosmos", "ESA", "ISRO", "CNSA", "JAXA",
  "Raytheon", "L3Harris", "Arianespace", "Blue Origin", "ULA",
  "Orion", "JWST", "Hubble", "Artemis", "ISS",
  "Satellite", "Spacecraft", "Payload", "Transponder", "Uplink", "Downlink",
  "Ground Station", "Earth Station", "Control Center",
  "Network", "Telecom", "ISP", "Infrastructure", "Critical Infrastructure",
  "Data Center", "Server", "Control System",
  "Signal", "Communication", "Broadcast",
  "Maritime", "Aviation", "Shipping", "Ship", "Vessel", "Port",
  "Aircraft", "Plane", "Flight", "Airport",
  "Military", "Defense", "Government", "NATO",
  "Army", "Navy", "Air Force", "Marines",
  "Ministry", "Agency", "Department",
  "Ukraine", "Russia", "China", "Iran", "North Korea", "Syria",
  "Europe", "Asia", "Africa", "America",
  "Energy", "Finance", "Healthcare", "Banking", "Insurance",
  "Telecommunications", "Utilities", "Transport",
  "Operator", "Provider", "Carrier", "Service",
  "Company", "Firm", "Corporation", "Organization",
  "System", "Platform", "Application",
  "Data", "Information", "Database",
  "User", "Customer", "Client", "Subscriber"
)

#' Категории целей (таксономия на русском)
#'
#' Именованный список с категориями целей и соответствующими паттернами.
#'
#' @format Named list of character vectors.
#' @export
#' @examples
#' names(spacecyberincidents::TARGET_CATEGORIES)
TARGET_CATEGORIES <- list(
  "Компания" = c(
    "Viasat", "Starlink", "Iridium", "Inmarsat", "Intelsat", "SES", "OneWeb",
    "SpaceX", "Thales", "Airbus", "Boeing", "Lockheed", "Northrop",
    "Raytheon", "L3Harris", "Arianespace", "Blue Origin", "ULA"
  ),
  "Навигационная система" = c(
    "GPS", "GLONASS", "Galileo", "BeiDou", "GNSS"
  ),
  "Космическое агентство" = c(
    "NASA", "Roscosmos", "ESA", "ISRO", "CNSA", "JAXA"
  ),
  "Космический аппарат / Миссия" = c(
    "Orion", "JWST", "Hubble", "Artemis", "ISS",
    "Satellite", "Spacecraft", "Payload", "Transponder", "Uplink", "Downlink"
  ),
  "Наземная инфраструктура" = c(
    "Ground Station", "Earth Station", "Control Center",
    "Network", "Telecom", "ISP", "Infrastructure", "Critical Infrastructure",
    "Data Center", "Server", "Control System"
  ),
  "Геополитическая цель" = c(
    "Ukraine", "Russia", "China", "Iran", "North Korea", "Syria",
    "Military", "Defense", "Government", "NATO",
    "Army", "Navy", "Air Force", "Marines",
    "Ministry", "Agency", "Department",
    "Europe", "Asia", "Africa", "America"
  ),
  "Отрасль" = c(
    "Maritime", "Aviation", "Shipping", "Energy", "Finance", "Healthcare",
    "Banking", "Insurance", "Telecommunications", "Utilities", "Transport",
    "Ship", "Vessel", "Port", "Aircraft", "Plane", "Flight", "Airport"
  ),
  "Общий термин" = c(
    "Operator", "Provider", "Carrier", "Service",
    "Company", "Firm", "Corporation", "Organization",
    "System", "Platform", "Application",
    "Data", "Information", "Database",
    "User", "Customer", "Client", "Subscriber",
    "Signal", "Communication", "Broadcast"
  )
)

# --------------------------------------------------------------------------
# Внутренние функции классификации (не экспортируются)
# --------------------------------------------------------------------------

# Rules distinguish thematic relevance, evidence level and classification completeness.
space_signal <- "\\b(satellites?|spacecraft|space station|space systems?|space sector|space industr(?:y|ies)|ground stations?|earth stations?|mission control|satcom|gnss|gps|glonass|beidou|starlink|viasat|inmarsat|iridium|intelsat|oneweb|spacex|nasa|roscosmos|esa|jaxa|isro|спутник[а-яё]*|космическ[а-яё]*|глонасс)\\b"
cyber_signal <- "\\b(cyber[ -]?(attacks?|incidents?|intrusions?|security|espionage|threats?)|hacked|hacking|hackers?|ransomware|malware|phishing|breach(?:es|ed)?|unauthori[sz]ed access|data leaks?|exfiltration|ddos|denial of service|jamming|spoofing|signal interference|signal disruption|vulnerabilit(?:y|ies)|cve-\\d{4}-\\d+|кибератак[а-яё]*|киберинцидент[а-яё]*|взлом[а-яё]*|глушени[а-яё]*|спуфинг[а-яё]*)\\b"
rule_detect <- function(x, pattern) stringr::str_detect(x, stringr::regex(pattern, ignore_case = TRUE))

#' @noRd
extract_target <- function(text) {
  # Specific names only; generic nouns and countries are not identified victims.
  names <- c("Viasat", "Starlink", "Iridium", "Inmarsat", "Intelsat", "OneWeb",
             "GPS", "GLONASS", "Galileo", "BeiDou", "GNSS", "SpaceX", "Thales",
             "Airbus", "Boeing", "Lockheed", "Northrop", "NASA", "Roscosmos",
             "ESA", "ISRO", "CNSA", "JAXA", "Raytheon", "L3Harris", "Arianespace",
             "Blue Origin", "Orion", "JWST", "Hubble", "Artemis", "ISS")
  matched <- names[vapply(names, function(n) rule_detect(text, paste0("\\b", n, "\\b")), logical(1))]
  if (length(matched) == 1L) toupper(matched) else "Unknown"
}

#' @noRd
categorize_target <- function(text) {
  if (is.na(text) || text == "Unknown") return("Неизвестно")
  for (cat_name in names(TARGET_CATEGORIES)) {
    if (toupper(text) %in% toupper(TARGET_CATEGORIES[[cat_name]])) return(cat_name)
  }
  "Неизвестно"
}

#' @noRd
classify_vector <- function(text) {
  patterns <- c(
    "Electronic Warfare (Jamming/Spoofing)" = "\\b(jamming|spoofing|signal interference|глушени[а-яё]*|спуфинг[а-яё]*)\\b",
    "Service Disruption / DoS" = "\\b(ddos|denial of service)\\b",
    "Data Exfiltration" = "\\b(exfiltration|data leaks?)\\b",
    "Insider Threat / Credential Compromise" = "\\b(insider threat|credential (theft|compromise)|stolen credentials|phishing)\\b",
    "Supply Chain Compromise" = "\\b(supply chain (attack|compromise)|compromised vendor)\\b",
    "Cyber Intrusion" = "\\b(hacked|hacking|ransomware|malware|breach(?:es|ed)?|unauthori[sz]ed access|cyber intrusion|взлом[а-яё]*)\\b",
    "Vulnerability Disclosure" = "\\b(vulnerabilit(?:y|ies)|cve-\\d{4}-\\d+)\\b",
    "Cyber Attack (General)" = "\\b(cyber[ -]?(attack|incident|espionage|threat)s?|кибератак[а-яё]*|киберинцидент[а-яё]*)\\b"
  )
  hit <- names(patterns)[vapply(patterns, function(p) rule_detect(text, p), logical(1))]
  if (length(hit)) hit[1] else "Unclassified"
}

#' @noRd
classify_segment <- function(text, target) {
  # Broad sector words alone are insufficient. Multiple plausible segments stay unknown.
  patterns <- c(
    "Maritime Segment" = "\\b(maritime|ships?|vessels?|shipping)\\b",
    "Aviation Segment" = "\\b(aviation|aircraft|airlines?|airports?)\\b",
    "Ground Segment" = "\\b(ground stations?|earth stations?|mission control|satellite control cent(?:er|re)s?)\\b",
    "User Segment" = "\\b(user terminals?|satellite terminals?|gnss receivers?|gps receivers?)\\b",
    "Space Segment" = "\\b(spacecraft|satellite payloads?|onboard|in orbit|transponders?)\\b",
    "Supply Chain" = "\\b(supply chain (attack|compromise)|compromised vendor)\\b"
  )
  hit <- names(patterns)[vapply(patterns, function(p) rule_detect(text, p), logical(1))]
  if (length(hit) == 1L) hit else "Unknown Segment"
}

#' @noRd
classify_publication <- function(title, description, full_text = NA_character_) {
  short <- paste(ifelse(is.na(title), "", title), ifelse(is.na(description), "", description))
  full <- ifelse(is.na(full_text), "", full_text)
  # Prefer headline/abstract. Otherwise use sentences that contain BOTH signals.
  pieces <- c(short, unlist(strsplit(full, "(?<=[.!?;])\\s+", perl = TRUE)))
  matches <- rule_detect(pieces, space_signal) & rule_detect(pieces, cyber_signal)
  both <- any(matches)
  evidence <- if (both) pieces[which(matches)[1L]] else short
  combined <- paste(short, full)
  space <- rule_detect(combined, space_signal)
  cyber <- rule_detect(combined, cyber_signal)
  physical <- rule_detect(short, "\\b(debris|collision|kinetic|anti[ -]?satellite|asat)\\b")
  kind <- if (both) "CANDIDATE" else if (space || cyber || (is.na(full_text) && nchar(trimws(short)) < 20L)) "REVIEW" else "OUT_OF_SCOPE"
  if (physical && !cyber) kind <- "OUT_OF_SCOPE"
  target <- extract_target(evidence)
  vector <- classify_vector(evidence)
  event_kind <- if (vector == "Vulnerability Disclosure") "VULNERABILITY" else if (
    rule_detect(evidence, "\\b(cyber[ -]?(attacks?|incidents?|intrusions?|espionage)|hacked|hacking|ransomware|malware|phishing|breach(?:es|ed)?|unauthori[sz]ed access|data leaks?|exfiltration|ddos|denial of service|jamming|spoofing|signal interference|signal disruption|кибератак[а-яё]*|киберинцидент[а-яё]*|взлом[а-яё]*|глушени[а-яё]*|спуфинг[а-яё]*)\\b")) "EVENT_INDICATION" else "CONTEXT_ONLY"
  if (kind == "CANDIDATE" && event_kind == "CONTEXT_ONLY") kind <- "REVIEW"
  segment <- if (both) classify_segment(evidence, target) else "Unknown Segment"
  if (kind == "OUT_OF_SCOPE" && physical) vector <- "Kinetic/Physical (Out of Scope)"
  data.frame(target = target, target_category = categorize_target(target),
             vector = vector, segment = segment, relevance = kind, event_kind = event_kind,
             evidence_basis = if (both && matches[1]) "metadata" else if (both) "full_text_sentence" else "insufficient",
             has_cve = rule_detect(evidence, "\\bCVE-\\d{4}-\\d{4,}\\b"),
             stringsAsFactors = FALSE)
}

#' Парсинг полного текста с прогресс-баром
#' @noRd
extract_full_text_with_progress <- function(urls, max_length = 5000, timeout = 10) {
  USER_AGENTS <- c(
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:125.0) Gecko/20100101 Firefox/125.0",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15",
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
  )
  
  n_urls <- length(urls)
  results <- character(n_urls)
  success_count <- 0
  error_count <- 0
  blocked_count <- 0
  
  cat(sprintf("  Начинаем парсинг %d URL...\n", n_urls))
  cat(sprintf("  Таймаут на URL: %d сек\n", timeout))
  cat(strrep("-", 60), "\n")
  start_time <- Sys.time()
  
  for (i in seq_along(urls)) {
    url <- urls[i]
    results[i] <- NA_character_
    
    if (i %% 10 == 0 || i == n_urls) {
      elapsed <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))
      avg_time <- if (i > 0) elapsed / i else 0
      remaining <- avg_time * (n_urls - i)
      pct <- round(100 * i / n_urls, 1)
      progress_msg <- paste0(
        "  [", i, "/", n_urls, "] (", pct, "%) | ",
        "Успех: ", success_count, " | Ошибок: ", error_count, " | ",
        "Заблокировано: ", blocked_count, " | ",
        "Прошло: ", round(elapsed, 0), "с | Осталось: ~", round(remaining, 0), "с"
      )
      cat(progress_msg, "\n")
      flush.console()
    }
    
    if (is.na(url) || url == "") next
    
    ua <- USER_AGENTS[(i %% length(USER_AGENTS)) + 1]
    
    tryCatch({
      resp <- httr2::request(url) |>
        httr2::req_headers(
          `User-Agent` = ua,
          `Accept` = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
          `Accept-Language` = "en-US,en;q=0.5"
        ) |>
        httr2::req_timeout(timeout) |>
        httr2::req_error(is_error = function(resp) FALSE) |>
        httr2::req_perform()
      
      status <- httr2::resp_status(resp)
      if (i <= 5) cat(sprintf("    URL #%d: статус %d\n", i, status))
      
      if (status == 403) {
        blocked_count <- blocked_count + 1
        next
      }
      if (status >= 400) {
        error_count <- error_count + 1
        next
      }
      
      page <- httr2::resp_body_html(resp)
      text <- page |>
        rvest::html_elements("article, .article-body, .post-content, main, .entry-content, .content, .story-body") |>
        rvest::html_text2() |>
        paste(collapse = " ") |>
        stringr::str_squish() |>
        stringr::str_trunc(max_length)
      
      if (stringr::str_length(text) < 100) {
        text <- page |>
          rvest::html_elements("body") |>
          rvest::html_text2() |>
          stringr::str_squish() |>
          stringr::str_trunc(max_length)
      }
      
      if (stringr::str_length(text) >= 100) {
        results[i] <- text
        success_count <- success_count + 1
      } else {
        error_count <- error_count + 1
      }
    }, error = function(e) {
      error_count <<- error_count + 1
      if (i <= 5) cat(sprintf("    URL #%d ОШИБКА: %s\n", i, e$message))
    })
    
    Sys.sleep(0.3)
  }
  
  cat(strrep("-", 60), "\n")
  cat(sprintf("  Парсинг завершён! Успешно: %d, Ошибок: %d, Заблокировано: %d, Всего: %d\n",
              success_count, error_count, blocked_count, n_urls))
  results
}

# --------------------------------------------------------------------------
# Главная функция пайплайна
# --------------------------------------------------------------------------

#' Отбор кандидатов и консервативная кластеризация
#'
#' Тематическая релевантность, полнота полей и уровень подтверждения
#' оцениваются отдельно. Неопределённые записи сохраняются для проверки.
#' @param corpus Очищенный корпус публикаций.
#' @param path_out Каталог результатов.
#' @param fetch_full_text Использовать полные тексты из кеша или сети.
#' @return list с компонентами verified, all_clusters и publication_review.
#' @export
verify_merge_label <- function(corpus,
    path_out = file.path(tempdir(), "spacecyber_processed"), fetch_full_text = TRUE) {
  stopifnot(is.data.frame(corpus), nrow(corpus) > 0,
            !anyNA(corpus$source_url), !anyDuplicated(corpus$source_url))
  dir.create(path_out, recursive = TRUE, showWarnings = FALSE)
  n <- nrow(corpus)
  message("Classifying ", n, " publications; no rows removed.")
  full <- rep(NA_character_, n)
  if (fetch_full_text) full <- cached_full_text(corpus$source_url)
  classified <- dplyr::bind_rows(lapply(seq_len(n), function(i) {
    classify_publication(corpus$title[i], corpus$description[i], full[i])
  }))
  d <- dplyr::bind_cols(corpus, classified)
  d$year_month <- format(d$published_date, "%Y-%m")
  d$needs_review <- d$relevance == "REVIEW" | d$target == "Unknown" |
    d$vector == "Unclassified" | grepl("^Unknown", d$segment) | is.na(d$year_month)
  d$has_full_text <- !is.na(full) & nzchar(full)
  d$review_reason <- vapply(seq_len(n), function(i) {
    reasons <- c(if (d$relevance[i] == "REVIEW") "insufficient_evidence",
      if (d$relevance[i] == "OUT_OF_SCOPE") "no_automatic_scope_match",
      if (d$target[i] == "Unknown") "target_unknown",
      if (d$vector[i] == "Unclassified") "vector_unknown",
      if (grepl("^Unknown", d$segment[i])) "segment_unknown",
      if (is.na(d$year_month[i])) "date_unknown")
    paste(reasons, collapse = ";")
  }, character(1))
  d$host <- tolower(sub("^https?://([^/:?#]+).*$", "\\1", d$source_url, ignore.case = TRUE))
  d$host <- sub("^www\\.", "", d$host)
  d$has_official <- grepl("(^|\\.)(cisa\\.gov|nasa\\.gov|esa\\.int|jaxa\\.jp|nist\\.gov)$", d$host)
  d$has_company <- d$target_category == "Компания"
  # Exact title hash plus a complete compatible key; never group unknown events.
  d$cluster_guard <- ifelse(d$relevance == "CANDIDATE" & !d$needs_review &
                              !is.na(d$title_hash) & nzchar(d$title_hash),
                            paste0("title-", d$title_hash), paste0("url-", seq_len(n)))
  safe_min <- function(x) if (all(is.na(x))) as.POSIXct(NA_real_, origin = "1970-01-01", tz = "UTC") else min(x, na.rm = TRUE)
  incidents <- d |>
    dplyr::group_by(target, target_category, year_month, vector, segment, relevance, event_kind, needs_review, cluster_guard) |>
    dplyr::summarise(
      n_mentions = dplyr::n(), n_titles = dplyr::n_distinct(title_hash),
      n_sources = dplyr::n_distinct(source_url),
      n_domains = dplyr::n_distinct(host),
      n_source_types = dplyr::n_distinct(source_type, na.rm = TRUE),
      sources_list = paste(sort(unique(source_url)), collapse = ", "),
      source_types_list = paste(sort(unique(source_type)), collapse = ", "),
      has_official = any(has_official), has_cve = any(has_cve), has_company = any(has_company),
      titles = paste(unique(title), collapse = " | "), first_seen = safe_min(published_date),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      confidence = dplyr::case_when(
        relevance == "OUT_OF_SCOPE" ~ "OUT_OF_SCOPE",
        relevance == "REVIEW" ~ "REVIEW",
        has_official & n_domains >= 2L ~ "HIGH",
        has_official | n_domains >= 2L ~ "MEDIUM",
        TRUE ~ "LOW"
      ),
      is_verified = relevance == "CANDIDATE",
      status = dplyr::if_else(is_verified, "CANDIDATE", relevance)
    ) |>
    dplyr::arrange(dplyr::desc(n_sources), dplyr::desc(n_mentions))
  final_db <- incidents |>
    dplyr::filter(is_verified) |>
    dplyr::select(target, target_category, vector, segment, year_month, n_mentions,
                  n_titles, n_sources, n_source_types, sources_list, source_types_list,
                  first_seen, confidence, has_official, has_cve, has_company, n_domains, needs_review, event_kind)
  # Keep a row for each input URL, but no copyrighted full-text contents.
  review <- d[, c("source_url", "raw_source", "source_type", "published_date", "target",
                 "target_category", "vector", "segment", "relevance", "event_kind", "evidence_basis",
                 "needs_review", "review_reason", "has_full_text", "cluster_guard")]
  if ("date_basis" %in% names(d)) review$date_basis <- d$date_basis
  stopifnot(nrow(review) == n, sum(incidents$n_mentions) == n,
            !anyDuplicated(review$source_url), all(corpus$source_url %in% review$source_url))
  saveRDS(review, file.path(path_out, "publication_review.rds"))
  saveRDS(incidents, file.path(path_out, "incidents_all_clusters.rds"))
  saveRDS(final_db, file.path(path_out, "incidents_verified_v1.rds"))
  print(table(review$relevance)); print(table(incidents$confidence))
  message("Candidates (not independently verified): ", nrow(final_db),
          "; partial candidates: ", sum(final_db$needs_review), "; full texts: ", sum(review$has_full_text))
  invisible(list(verified = final_db, all_clusters = incidents, publication_review = review))
}
