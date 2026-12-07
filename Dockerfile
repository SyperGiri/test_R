FROM rocker/verse:4.4.3

WORKDIR /opt/project
COPY . /opt/project

# Install runtime dependencies declared in DESCRIPTION and the package itself.
RUN install2.r --error remotes rmarkdown knitr && \
    Rscript --vanilla -e 'remotes::install_local(".", dependencies = NA, upgrade = "never", build_vignettes = FALSE)' && \
    Rscript --vanilla -e 'stopifnot(requireNamespace("spacecyberincidents", quietly = TRUE))' && \
    quarto --version

ENTRYPOINT ["Rscript", "--vanilla", "/opt/project/scripts/run.R"]
CMD ["snapshot", "/results"]
