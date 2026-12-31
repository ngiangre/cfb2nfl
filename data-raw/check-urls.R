# Every URL the site has published still resolves (feature F30, decision
# 0084). site/urls.txt lists them, one path under docs/ per line: the pages,
# every card at its old flat URL (now a redirect) and its folder URL, every
# alias, and every public man page. A URL leaves the list only in the PR that
# removes it on purpose (a deleted function's man page), so the diff shows it.
#
#   Rscript data-raw/check-urls.R            # after data-raw/build-site.R
#   Rscript data-raw/check-urls.R --update   # add the URLs the build now has
#
# --update appends the current cards and public man pages and never drops a
# line; prune by hand.

docs <- "docs"
ledger <- file.path("site", "urls.txt")
front <- function(path) {
  lines <- readLines(path, warn = FALSE)
  end <- which(lines == "---")
  if (length(end) < 2 || end[1] != 1) {
    return(list())
  }
  yaml::yaml.load(paste(lines[2:(end[2] - 1)], collapse = "\n"))
}
current <- function() {
  cards <- list.files(file.path("vignettes", "cards"))
  cards <- cards[file.exists(file.path(
    "vignettes",
    "cards",
    cards,
    "index.qmd"
  ))]
  pages <- list.files("vignettes", "[.]qmd$")
  pages <- pages[!startsWith(pages, "_")]
  qmds <- c(
    file.path("vignettes", pages),
    file.path("vignettes", "cards", cards, "index.qmd")
  )
  aliases <- unlist(lapply(qmds, \(q) {
    a <- front(q)$aliases
    if (length(a)) file.path(dirname(q), a) else character()
  }))
  rd <- list.files("man", "[.]Rd$", full.names = TRUE)
  public <- rd[
    !vapply(
      rd,
      \(f) {
        any(grepl(
          "\\keyword{internal}",
          readLines(f, warn = FALSE),
          fixed = TRUE
        ))
      },
      TRUE
    )
  ]
  urls <- c(
    "index.html",
    "NEWS.html",
    "LICENSE.html",
    "CITATION.html",
    file.path("vignettes", sub("[.]qmd$", ".html", pages)),
    file.path("vignettes", "cards", cards, "index.html"),
    aliases,
    file.path("man", sub("[.]Rd$", ".html", basename(public)))
  )
  # Resolve ../ in the alias paths.
  unique(vapply(
    urls,
    \(u) {
      parts <- strsplit(u, "/", fixed = TRUE)[[1]]
      out <- character()
      for (p in parts) {
        if (p == "..") out <- utils::head(out, -1) else out <- c(out, p)
      }
      paste(out, collapse = "/")
    },
    "",
    USE.NAMES = FALSE
  ))
}

if ("--update" %in% commandArgs(trailingOnly = TRUE)) {
  old <- if (file.exists(ledger)) readLines(ledger) else character()
  writeLines(sort(union(old, current())), ledger)
  message("site/urls.txt: ", length(union(old, current())), " URLs")
  quit(save = "no")
}

urls <- readLines(ledger)
missing <- urls[!file.exists(file.path(docs, urls))]
unlisted <- setdiff(current(), urls)
if (length(unlisted)) {
  message(
    "Not in site/urls.txt yet (run with --update): ",
    paste(unlisted, collapse = ", ")
  )
}
if (length(missing)) {
  stop(
    length(missing),
    " published URL(s) do not resolve:\n",
    paste(missing, collapse = "\n")
  )
}
message("All ", length(urls), " published URLs resolve.")
