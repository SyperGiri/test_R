# Restore the previously computed broad analytical view; no collection or reclassification.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1L)
work <- args[[1L]]
stopifnot(!file.exists(work))
roots <- c('/archive', '/results')
find_files <- function(pattern) unique(unlist(lapply(roots, function(p) if (dir.exists(p)) list.files(p, pattern=pattern, recursive=TRUE, full.names=TRUE) else character())))
files <- find_files('^incidents_verified_v1[.]rds$')
files <- files[grepl('online-review|online-classification-test', files)]
if (!length(files)) stop('Archived online-review / online-classification-test data not found. No results changed.')
# First prefer a complete archived snapshot with its matching corpus.
files <- files[order(!file.exists(file.path(dirname(files), 'corpus_mentions_v1.rds')), files)]
chosen <- NULL
for (f in files) {
  x <- tryCatch(readRDS(f), error=function(e) NULL)
  if (is.data.frame(x) && nrow(x) == 447L) { chosen <- f; candidates <- x; break }
}
if (is.null(chosen)) stop('The actual 447-row result was not found. No replacement with invented or unrelated data.')
corp_path <- file.path(dirname(chosen), 'corpus_mentions_v1.rds')
if (!file.exists(corp_path)) {
  possible <- find_files('^corpus_mentions_v1[.]rds$')
  possible <- possible[grepl('merge-test|online-review-input|online-review|update-test', possible)]
  corp_path <- NULL
  for (p in possible) {
    x <- tryCatch(readRDS(p), error=function(e) NULL)
    if (is.data.frame(x) && nrow(x)==1246L && !anyDuplicated(x$source_url)) { corp_path <- p; break }
  }
  if (is.null(corp_path)) stop('Matching 1246-publication corpus not found.')
}
corpus <- readRDS(corp_path)
stopifnot(nrow(corpus)==1246L, !anyNA(corpus$source_url), !anyDuplicated(corpus$source_url))
needed <- c('target_category','vector','segment','year_month','n_sources','sources_list','confidence')
stopifnot(all(needed %in% names(candidates)))
urls <- unique(trimws(unlist(strsplit(as.character(candidates$sources_list), ', ', fixed=TRUE))))
stopifnot(length(urls)>0L, !anyNA(urls), all(urls %in% corpus$source_url))
# Current strict run is a different cohort; preserve it and show it separately.
current_dir <- '/results/final/data/processed'
current <- NULL
if (file.exists(file.path(current_dir,'corpus_mentions_v1.rds')) && file.exists(file.path(current_dir,'incidents_verified_v1.rds'))) {
  cur_c <- readRDS(file.path(current_dir,'corpus_mentions_v1.rds'))
  cur_i <- readRDS(file.path(current_dir,'incidents_verified_v1.rds'))
  current <- data.frame(corpus=nrow(cur_c), candidates=nrow(cur_i), previous_urls_retained=all(corpus$source_url %in% cur_c$source_url))
}
message('Archived analytical cohort: ', nrow(corpus), ' publications / ', nrow(candidates), ' candidates')
if (!is.null(current)) print(current)
for (p in c('data','output','output/figures','reports')) dir.create(file.path(work,p),recursive=TRUE,showWarnings=FALSE)
saveRDS(candidates,file.path(work,'data/incidents_verified_v1.rds'))
# Keep matching corpus with the analytical set; not the newer corpus.
saveRDS(corpus,file.path(work,'data/corpus_mentions_v1.rds'))
saveRDS(current,file.path(work,'data/current_summary.rds'))
spacecyberincidents::export_db(path_in=file.path(work,'data'),path_out=file.path(work,'output'))
spacecyberincidents::plot_eda(path_in=file.path(work,'data'),path_out=file.path(work,'output/figures'))
figs <- file.path(work,'output/figures',c('fig1_timeline.png','fig2_vectors.png','fig3_targets.png','fig4_segments.png'))
stopifnot(all(file.exists(figs)),all(file.info(figs)$size>0))
stopifnot(nrow(readr::read_csv(file.path(work,'output/space_cyber_db.csv'),show_col_types=FALSE))==447L)
stopifnot(file.copy('/patch/extended_dashboard.qmd',file.path(work,'reports/report.qmd')))
quarto <- Sys.which('quarto')
stopifnot(nzchar(quarto))
status <- system2(quarto,c('render',shQuote(file.path(work,'reports/report.qmd')),'--to','html'))
stopifnot(status==0L,file.exists(file.path(work,'reports/report.html')),file.info(file.path(work,'reports/report.html'))$size>0)
writeLines(c('OK','Archived analytical cohort: 1246 publications; 447 candidates.',paste('Candidate source:',chosen),paste('Corpus source:',corp_path)),file.path(work,'RUN_COMPLETE.txt'))
cat('DASHBOARD COMPLETE: ',work,'\n',sep='')
