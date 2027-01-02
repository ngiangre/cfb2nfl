# Build the site into docs/ (decision 0084, which replaced altdoc's
# render_docs() from decision 0006). CI runs this in site.yaml; run it the same
# way locally from the project root:
#
#   Rscript data-raw/build-site.R [--workers=4]
#
# Prereqs (as in CI): the package dependencies are installed (cfb2nfl itself
# is not, decision 0042), data/ holds the release and the pipeline is current
# (targets::tar_make()), so the pages that read targets have them. Quarto
# skips projects under a hidden directory, so build from a checkout whose path
# has no dot-directory (not .claude/worktrees/).
#
# Steps:
#   1. Assemble the Quarto project in _quarto/ (keeping _quarto/_freeze, the
#      freeze cache site.yaml restores): site/_quarto.yml, site/custom.scss,
#      README/NEWS/LICENSE, a citation page and the vignette sources.
#   2. Execute every page whose freeze entry is stale in parallel: Quarto
#      keys it on the MD5 of the page source, and a card is also stale when
#      its thumb.json changed (a changed R/ builder stales the thumbnail, the
#      author re-renders the card, and the new sidecar re-runs it here).
#      A page is also stale when a checkout file its front matter lists
#      under `depends:` changed (the leaderboard pages read the model
#      registry through the targets store, which the source hash cannot see).
#      Each page runs in a throwaway project that holds only its folder,
#      and its freeze entry is copied back. Pages
#      that read other files at knit time (reference.qmd reads man/,
#      pipeline.qmd the targets store) always run: their source hash cannot
#      see those inputs.
#   3. Render the project once; every page now comes from the freeze cache.
#   4. Write the man pages straight from the Rd files with tools::Rd2HTML():
#      they run no code, and rendering ~350 of them through Quarto cost about
#      4 minutes a build. Internal (@keywords internal) pages get none, as
#      before.

args <- commandArgs(trailingOnly = TRUE)
workers_arg <- sub("^--workers=", "", grep("^--workers=", args, value = TRUE))
workers <- if (length(workers_arg)) {
  as.integer(workers_arg)
} else {
  max(1L, parallel::detectCores() - 1L)
}

root <- normalizePath(".")
Sys.setenv(CFB2NFL_ROOT = root)
proj <- file.path(root, "_quarto")
docs <- file.path(root, "docs")
always_run <- c("vignettes/pipeline.qmd", "vignettes/reference.qmd")
started <- Sys.time()
step <- function(...) {
  message(sprintf(
    "[%5.0f s] %s",
    as.numeric(difftime(Sys.time(), started, units = "secs")),
    paste0(...)
  ))
}
copy_tree <- function(from, to, files) {
  for (d in unique(dirname(file.path(to, files)))) {
    dir.create(d, recursive = TRUE, showWarnings = FALSE)
  }
  all(file.copy(file.path(from, files), file.path(to, files), overwrite = TRUE))
}

# 1. Assemble ---------------------------------------------------------------
step("assembling ", proj)
dir.create(proj, showWarnings = FALSE)
old <- list.files(proj, all.files = TRUE, no.. = TRUE, full.names = TRUE)
unlink(old[basename(old) != "_freeze"], recursive = TRUE)
file.copy(list.files("site", full.names = TRUE), proj)
file.copy(c("README.md", "NEWS.md", "LICENSE.md"), proj)
writeLines("{{< include README.md >}}", file.path(proj, "index.md"))
cite <- utils::citation(auto = as.list(read.dcf("DESCRIPTION")[1, ]))
writeLines(
  c(
    "# Citation",
    "",
    "To cite package \u2018cfb2nfl\u2019 in publications use:",
    "",
    format(cite, style = "html")
  ),
  file.path(proj, "CITATION.md")
)
# Sources only: a local checkout's vignettes/ also holds rendered HTML.
src <- list.files("vignettes", recursive = TRUE, all.files = TRUE)
src <- src[
  !grepl(
    "(^|/)[^/]*_files/|[.]html$|^_freeze/|(^|/)[.]quarto|[.]DS_Store$",
    src
  )
]
stopifnot(copy_tree("vignettes", file.path(proj, "vignettes"), src))

# 2. Execute stale pages in parallel ----------------------------------------
pages <- file.path("vignettes", src[grepl("[.]qmd$", src)])
pages <- pages[!startsWith(basename(pages), "_")]
runs_r <- vapply(
  pages,
  \(p) any(grepl("^```+\\s*\\{r", readLines(file.path(proj, p), warn = FALSE))),
  TRUE
)
pages <- pages[runs_r]
freeze_dir <- function(page) {
  file.path("_freeze", tools::file_path_sans_ext(page))
}
frozen_hash <- function(page) {
  json <- file.path(proj, freeze_dir(page), "execute-results", "html.json")
  if (file.exists(json)) jsonlite::read_json(json)$hash else ""
}
# A card's freeze entry records the thumbnail sidecar it was rendered with.
sidecar <- function(page) file.path(dirname(page), "thumb.json")
sidecar_record <- function(page) {
  file.path(proj, freeze_dir(page), "thumb.json.md5")
}
sidecar_changed <- function(page) {
  json <- file.path(proj, sidecar(page))
  if (!file.exists(json)) {
    return(FALSE)
  }
  rec <- sidecar_record(page)
  !file.exists(rec) || !identical(readLines(rec), unname(tools::md5sum(json)))
}
# The MD5s of the checkout files a page lists under `depends:` ("" for none),
# recorded beside its freeze entry when it executes.
depends_hash <- function(page) {
  lines <- readLines(file.path(proj, page), warn = FALSE)
  end <- which(lines == "---")
  if (length(end) < 2 || end[1] != 1) {
    return("")
  }
  deps <- unlist(
    yaml::yaml.load(paste(lines[2:(end[2] - 1)], collapse = "\n"))$depends
  )
  if (!length(deps)) {
    return("")
  }
  paste(deps, unname(tools::md5sum(deps)), sep = "=", collapse = ";")
}
depends_record <- function(page) {
  file.path(proj, freeze_dir(page), "depends.md5")
}
depends_changed <- function(page) {
  now <- depends_hash(page)
  if (!nzchar(now)) {
    return(FALSE)
  }
  rec <- depends_record(page)
  !file.exists(rec) || !identical(readLines(rec), now)
}
source_hash <- unname(tools::md5sum(file.path(proj, pages)))
stale <- pages[
  pages %in%
    always_run |
    vapply(pages, frozen_hash, "") != source_hash |
    vapply(pages, sidecar_changed, TRUE) |
    vapply(pages, depends_changed, TRUE)
]
step(
  length(pages),
  " pages run R code; ",
  length(stale),
  " to execute on ",
  workers,
  " workers"
)

# One page in a project of its own: the config, the theme and the page's
# folder (a card's folder, or vignettes/ without the cards and the explorer
# data). Its freeze entry lands at the same project-relative path.
run_page <- function(page) {
  tmp <- tempfile("site-page-")
  dir.create(tmp)
  yml <- readLines(file.path(proj, "_quarto.yml"))
  writeLines(
    sub("output-dir: .*", "output-dir: _site", yml),
    file.path(tmp, "_quarto.yml")
  )
  file.copy(file.path(proj, "custom.scss"), tmp)
  folder <- dirname(page)
  files <- list.files(
    file.path(proj, folder),
    recursive = TRUE,
    all.files = TRUE
  )
  if (folder == "vignettes") {
    files <- files[!grepl("^(cards|explorer-data)/", files)]
  }
  copy_tree(file.path(proj, folder), file.path(tmp, folder), files)
  t0 <- Sys.time()
  owd <- setwd(tmp)
  on.exit(setwd(owd))
  log <- suppressWarnings(system2(
    "quarto",
    c("render", page, "--to", "html"),
    stdout = TRUE,
    stderr = TRUE
  ))
  list(
    page = page,
    ok = is.null(attr(log, "status")),
    log = log,
    secs = as.numeric(difftime(Sys.time(), t0, units = "secs")),
    tmp = tmp
  )
}
# The slowest pages first, so the last worker does not start one late.
order_by <- c(always_run, grep("/cards/", stale, value = TRUE, invert = TRUE))
stale <- c(intersect(order_by, stale), setdiff(stale, order_by))
results <- parallel::mclapply(
  stale,
  run_page,
  mc.cores = workers,
  mc.preschedule = FALSE
)
failed <- character()
for (r in results) {
  if (inherits(r, "try-error") || !isTRUE(r$ok)) {
    failed <- c(failed, if (is.list(r)) r$page else as.character(r))
    message(paste(if (is.list(r)) r$log else r, collapse = "\n"))
    next
  }
  step(sprintf("%5.1f s  %s", r$secs, r$page))
  entry <- freeze_dir(r$page)
  unlink(file.path(proj, entry), recursive = TRUE)
  stopifnot(copy_tree(
    file.path(r$tmp, entry),
    file.path(proj, entry),
    list.files(file.path(r$tmp, entry), recursive = TRUE, all.files = TRUE)
  ))
  json <- file.path(proj, sidecar(r$page))
  if (file.exists(json)) {
    writeLines(unname(tools::md5sum(json)), sidecar_record(r$page))
  }
  deps <- depends_hash(r$page)
  if (nzchar(deps)) {
    writeLines(deps, depends_record(r$page))
  }
  # Widget libraries the page needs; the same files for every page.
  libs <- file.path(r$tmp, "_freeze", "site_libs")
  if (dir.exists(libs)) {
    copy_tree(
      libs,
      file.path(proj, "_freeze", "site_libs"),
      list.files(libs, recursive = TRUE, all.files = TRUE)
    )
  }
  unlink(r$tmp, recursive = TRUE)
}
if (length(failed)) {
  stop("These pages failed to render: ", paste(failed, collapse = ", "))
}

# 3. Render the project from the freeze cache -------------------------------
step("rendering the project")
status <- system2("quarto", c("render", proj))
if (!identical(status, 0L)) {
  stop("quarto render failed with status ", status)
}

# 4. Man pages ---------------------------------------------------------------
step("writing man pages")
rd_files <- list.files("man", "[.]Rd$", full.names = TRUE)
rds <- lapply(rd_files, tools::parse_Rd)
meta <- function(rd, tag) {
  hit <- Filter(\(s) identical(attr(s, "Rd_tag"), paste0("\\", tag)), rd)
  vapply(hit, \(s) trimws(paste(unlist(s), collapse = "")), "")
}
public <- !vapply(rds, \(rd) "internal" %in% meta(rd, "keyword"), TRUE)
page_of <- tools::file_path_sans_ext(basename(rd_files))
aliases <- lapply(rds, meta, "alias")
links <- stats::setNames(
  rep(paste0("../../cfb2nfl/html/", page_of, ".html"), lengths(aliases)),
  unlist(aliases)
)[rep(public, lengths(aliases))]
man_dir <- file.path(docs, "man")
dir.create(man_dir, showWarnings = FALSE)
file.copy(file.path("site", "man.css"), man_dir, overwrite = TRUE)
nav <- paste0(
  "<nav class=\"man-nav\"><a href=\"../index.html\">cfb2nfl</a>",
  " <a href=\"../vignettes/reference.html\">Reference</a></nav>"
)
for (i in which(public)) {
  out <- file.path(man_dir, paste0(page_of[i], ".html"))
  # Links to internal pages have no target; they print as plain code.
  suppressWarnings(tools::Rd2HTML(
    rds[[i]],
    out = out,
    package = "cfb2nfl",
    stylesheet = "man.css",
    Links = links,
    Links2 = character()
  ))
  html <- readLines(out, warn = FALSE)
  html <- gsub("../../cfb2nfl/html/", "", html, fixed = TRUE)
  html <- sub("<body>", paste0("<body>", nav), html, fixed = TRUE)
  html <- gsub(
    "00Index.html",
    "../vignettes/reference.html",
    html,
    fixed = TRUE
  )
  writeLines(html, out)
}
step(sum(public), " man pages; site built in ", docs)
