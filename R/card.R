# Figure cards (feature F25): one question, one figure. A card's builder
# returns one ggplot; the card saves it as a static thumbnail for the
# Investigations wall and shows it as an interactive figure on its page.
# Thumbnails are committed, so a sidecar of hashes lets the style check tell
# when a thumbnail no longer matches its card's code or the R/ functions it
# calls (file times are useless: a fresh checkout resets them).

#' Where a card lives in the checkout
#'
#' Each card is a folder, `vignettes/cards/<id>/`, holding its page
#' (`index.qmd`) and its committed thumbnail (`thumb.png`, `thumb.json`;
#' decision 0084). altdoc renders a copy of the vignettes under `_quarto/`,
#' which git ignores, so card paths resolve against the checkout
#' (`CFB2NFL_ROOT`, else the package root) to keep thumbnails where they are
#' committed.
#'
#' @param input The file being rendered, with its directory (the card id is
#'   the directory's name).
#' @param root The checkout root.
#' @param id A card id.
#' @return `card_root()`: the checkout root. `card_source()`: the card's
#'   `index.qmd` in the checkout. `card_path()`: the `index.qmd` of card
#'   `id`. `card_paths()`: every card's `index.qmd`, sorted by id.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' card_root()
#' card_source("_quarto/vignettes/cards/naive-baseline/index.rmarkdown")
#' card_path("naive-baseline")
#' head(basename(dirname(card_paths())))
#' }
card_root <- function() {
  root <- Sys.getenv("CFB2NFL_ROOT")
  if (nzchar(root)) root else pkgload::pkg_path()
}

#' @rdname card_root
#' @export
card_source <- function(
  input = knitr::current_input(dir = TRUE),
  root = card_root()
) {
  # Quarto knits an intermediate `index.rmarkdown` in the card's folder.
  card_path(basename(dirname(input)), root = root)
}

#' @rdname card_root
#' @export
card_path <- function(id, root = card_root()) {
  stopifnot("`id` must be card ids (strings)." = is.character(id))
  file.path(root, "vignettes", "cards", id, "index.qmd")
}

#' @rdname card_root
#' @export
card_paths <- function(root = card_root()) {
  ids <- sort(list.files(file.path(root, "vignettes", "cards")))
  paths <- card_path(ids, root = root)
  paths[file.exists(paths)]
}

#' A throwaway copy of the checkout's card machinery inputs
#'
#' Copies what the card functions read (`R/`, the card registries, the
#' dictionaries, the feature list, the card template and one real card's
#' folder) into
#' a temporary directory, so an example or test can write thumbnails, start a
#' card or edit a card without touching the checkout.
#'
#' @param card_id The id of the real card to copy.
#' @param root The checkout root to copy from.
#' @return The temporary project's root directory.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' root <- write_card_project("naive-baseline")
#' list.files(file.path(root, "vignettes"), recursive = TRUE)
#' }
write_card_project <- function(card_id, root = card_root()) {
  copy <- tempfile("cfb2nfl-cards-")
  from <- function(...) file.path(root, ...)
  to <- function(...) file.path(copy, ...)
  for (d in c("R", "inst", "product", "vignettes/cards", "data")) {
    dir.create(to(d), recursive = TRUE)
  }
  file.copy(from("R"), copy, recursive = TRUE)
  file.copy(from("inst", "cards"), to("inst"), recursive = TRUE)
  file.copy(from("inst", "dict"), to("inst"), recursive = TRUE)
  file.copy(from("product", "features.md"), to("product"))
  file.copy(from("vignettes", "_card-template.qmd"), to("vignettes"))
  dir.create(to("vignettes", "cards", card_id))
  file.copy(
    from("vignettes", "cards", card_id, "index.qmd"),
    to("vignettes", "cards", card_id)
  )
  stamp <- from("data", ".release-date")
  if (file.exists(stamp)) {
    file.copy(stamp, to("data"))
  } else {
    writeLines(format(Sys.Date()), to("data", ".release-date"))
  }
  copy
}

#' Read a card's lines
#'
#' The one place the card helpers read a card file.
#'
#' @param card Path to a card's `index.qmd`.
#' @param encoding Passed to [readLines()]: the style check reads `"UTF-8"`,
#'   the code hash the native encoding it was first recorded in.
#' @return A character vector, one element per line.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' head(read_card_lines(card_path("naive-baseline")), 3)
#' }
read_card_lines <- function(card, encoding = "unknown") {
  readLines(card, warn = FALSE, encoding = encoding)
}

#' The R code of a card
#'
#' The lines inside a card's ```` ```{r} ```` chunks. Front matter and text
#' are left out, so editing a card's question or tags does not stale its
#' thumbnail.
#'
#' @param card Path to a card's `index.qmd`.
#' @return A character vector of code lines.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' card_code(card_path("naive-baseline"))
#' }
card_code <- function(card) {
  stopifnot(is.character(card), length(card) == 1L)
  lines <- read_card_lines(card)
  open <- grepl("^\\s*```+\\s*\\{r", lines)
  close <- grepl("^\\s*```+\\s*$", lines)
  inside <- FALSE
  keep <- logical(length(lines))
  for (i in seq_along(lines)) {
    if (!inside && open[i]) {
      inside <- TRUE
    } else if (inside && close[i]) {
      inside <- FALSE
    } else {
      keep[i] <- inside
    }
  }
  lines[keep]
}

#' Every top-level function in a project's `R/`, with a hash of its code
#'
#' Parsed from the files rather than the loaded namespace, so the style
#' check needs no package load. Each entry keeps the function expression
#' (to trace what it calls) and a hash of its source tokens without
#' comments, so comment and layout edits do not stale a thumbnail, and the
#' hash is the same on every platform and R version.
#'
#' @param root The project root.
#' @return A named list, one element per function (named for it), each a list
#'   of `expr` (the function expression) and `hash` (a hash string).
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' index <- read_function_index(card_root())
#' head(names(index))
#' index$theme_card$hash
#' }
read_function_index <- function(root = card_root()) {
  files <- list.files(file.path(root, "R"), "[.][Rr]$", full.names = TRUE)
  index <- list()
  for (f in files) {
    exprs <- parse(f, keep.source = TRUE)
    refs <- attr(exprs, "srcref")
    for (i in seq_along(exprs)) {
      e <- exprs[[i]]
      is_fn_def <- is.call(e) &&
        is.name(e[[1]]) &&
        as.character(e[[1]]) %in% c("<-", "=") &&
        is.name(e[[2]]) &&
        is.call(e[[3]]) &&
        identical(e[[3]][[1]], as.name("function"))
      if (!is_fn_def) {
        next
      }
      pd <- utils::getParseData(
        parse(text = as.character(refs[[i]]), keep.source = TRUE)
      )
      tokens <- pd$text[pd$terminal & pd$token != "COMMENT"]
      index[[as.character(e[[2]])]] <- list(
        expr = e[[3]],
        hash = rlang::hash(tokens)
      )
    }
  }
  index
}

# Card plumbing that saves, shows or checks a figure but does not shape it;
# editing it should not stale every thumbnail.
card_machinery <- c(
  "card_thumbnail",
  "card_interactive",
  "card_footer",
  "card_freshness",
  "card_functions",
  "card_hashes",
  "card_code",
  "card_root",
  "card_source",
  "card_path",
  "card_paths",
  "read_card_vocabulary",
  "read_card_lines",
  "read_thumb_sidecar",
  "qmd_front_matter",
  "read_function_index",
  "data_release_date",
  "record_release_date",
  "write_release_stamp"
)

#' The cfb2nfl functions a card calls
#'
#' Every function defined in `R/` that the card's code names, plus every one
#' those call in turn, so a change to a helper deep in a builder still stales
#' the thumbnail. The card machinery (saving, showing and checking the
#' figure) is left out: it does not change what the figure shows.
#'
#' @param card Path to a card's `index.qmd`.
#' @param root The checkout root.
#' @param index The parsed `R/` functions (built from `root` if not given).
#' @return A sorted character vector of function names.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' card <- card_path("naive-baseline")
#' # The card's helpers and what they call; the card plumbing is left out.
#' card_functions(card)
#' }
card_functions <- function(
  card,
  root = card_root(),
  index = read_function_index(root)
) {
  stopifnot(is.character(card), length(card) == 1L)
  index <- index[setdiff(names(index), card_machinery)]
  exprs <- parse(text = card_code(card), keep.source = FALSE)
  found <- intersect(all.names(exprs), names(index))
  queue <- found
  while (length(queue) > 0) {
    new <- setdiff(
      intersect(all.names(index[[queue[[1]]]]$expr), names(index)),
      found
    )
    queue <- c(queue[-1], new)
    found <- c(found, new)
  }
  sort(found)
}

#' The hashes a card's thumbnail sidecar records
#'
#' A hash of the card's code ([card_code()]), of every `R/` function it
#' calls ([card_functions()]) and of every checkout file its front matter
#' lists under `depends:` (a registry the figure reads through the pipeline,
#' such as `inst/models/candidates.yml`), so [card_freshness()] can tell
#' whether any changed since the thumbnail was saved.
#'
#' @inheritParams card_functions
#' @param root The checkout root the `depends:` paths are relative to.
#' @return A list: `code_hash` (one string), `functions` (a named list of
#'   function hashes) and, when the card lists `depends:`, `inputs` (a named
#'   list of file MD5s).
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' card <- card_path("naive-baseline")
#' str(card_hashes(card))
#' }
card_hashes <- function(
  card,
  root = card_root(),
  index = read_function_index(root)
) {
  fns <- card_functions(card, index = index)
  out <- list(
    code_hash = rlang::hash(card_code(card)),
    functions = stats::setNames(lapply(fns, \(f) index[[f]]$hash), fns)
  )
  inputs <- read_card_inputs(card, root = root)
  if (length(inputs)) {
    out$inputs <- inputs
  }
  out
}

#' Read the MD5s of the files a card depends on
#'
#' The boundary reader behind [card_hashes()]: the checkout files a card's
#' front matter lists under `depends:` (a registry its figure reads through
#' the pipeline), hashed so a change stales the thumbnail.
#'
#' @param card Path to the card.
#' @param root The checkout root the `depends:` paths are relative to.
#' @return A named list of MD5 strings, one per `depends:` path; empty when
#'   the card lists none.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' read_card_inputs(card_path("model-leaderboard"))
#' }
read_card_inputs <- function(card, root = card_root()) {
  depends <- unlist(qmd_front_matter(read_card_lines(card))$meta$depends)
  if (!length(depends)) {
    return(list())
  }
  files <- file.path(root, depends)
  missing <- depends[!file.exists(files)]
  if (length(missing)) {
    cli::cli_abort(
      "{.field depends:} lists missing file{?s} {.path {missing}}."
    )
  }
  as.list(stats::setNames(unname(tools::md5sum(files)), depends))
}

#' Wrap a card figure's title and subtitle to the thumbnail's width
#'
#' At [theme_card()] sizes an 8-inch thumbnail fits about 40 title and 55
#' subtitle characters per line; longer ones would run off the edge.
#'
#' @param p A ggplot.
#' @param title_width,subtitle_width Characters per line.
#' @return `p` with wrapped labels.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' p <- ggplot2::ggplot(
#'   tibble::tibble(group = c("Running back", "Linebacker"), share = c(0.5, 0.25)),
#'   ggplot2::aes(group, share)
#' ) +
#'   ggplot2::geom_col() +
#'   ggplot2::labs(
#'     title = "What share of players in each position group were drafted?",
#'     subtitle = "Draft-eligible seasons, 2010 to 2026"
#'   ) +
#'   theme_card()
#' wrapped <- card_label_wrap(p)
#' cat(wrapped$labels$title)
#' }
card_label_wrap <- function(p, title_width = 40, subtitle_width = 55) {
  stopifnot(inherits(p, "ggplot"))
  wrap <- function(x, width) {
    if (is.null(x) || !is.character(x)) {
      return(x)
    }
    paste(strwrap(x, width), collapse = "\n")
  }
  p +
    ggplot2::labs(
      title = wrap(p$labels$title, title_width),
      subtitle = wrap(p$labels$subtitle, subtitle_width)
    )
}

#' Save a card's thumbnail and its freshness sidecar
#'
#' Writes `thumb.png` and `thumb.json` beside the card; the sidecar records a hash
#' of the card's R code, a hash of every package function it calls
#' ([card_functions()]) and the data release, for [card_freshness()].
#' Called inside the card while it renders, so `card` defaults to the file
#' being knit, resolved to its source under `vignettes/` ([card_source()]).
#'
#' @param p A ggplot (styled with [theme_card()]).
#' @param id The card id (its folder's name).
#' @param card Path to the card file.
#' @param release The data release date, or `NULL`.
#' @param dir Thumbnail directory: the card's folder.
#' @param root The checkout root (whose `R/` functions are hashed).
#' @param width,height Size in inches.
#' @param dpi Resolution.
#' @return The PNG path, invisibly.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' root <- write_card_project("naive-baseline")
#' card <- card_path("naive-baseline", root = root)
#' p <- ggplot2::ggplot(
#'   tibble::tibble(group = c("Running back", "Linebacker"), share = c(0.5, 0.25)),
#'   ggplot2::aes(group, share)
#' ) +
#'   ggplot2::geom_col() +
#'   ggplot2::labs(
#'     title = "What share of players in each position group were drafted?",
#'     subtitle = "Draft-eligible seasons, 2010 to 2026"
#'   ) +
#'   theme_card()
#' png <- card_thumbnail(
#'   p,
#'   "naive-baseline",
#'   card = card,
#'   release = as.Date("2026-11-29"),
#'   root = root
#' )
#' list.files(dirname(card))
#' card_freshness(card, root = root)$status
#' }
card_thumbnail <- function(
  p,
  id,
  card = card_source(root = root),
  release = NULL,
  dir = dirname(card),
  root = card_root(),
  width = 8,
  height = 5.5,
  dpi = 120
) {
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  png <- file.path(dir, "thumb.png")
  ggplot2::ggsave(
    png,
    card_label_wrap(p),
    width = width,
    height = height,
    dpi = dpi,
    bg = "white",
    device = ragg::agg_png
  )
  side <- c(
    list(
      id = id,
      release = if (is.null(release)) NULL else format(release, "%Y-%m-%d")
    ),
    card_hashes(card, root = root)
  )
  jsonlite::write_json(
    side,
    file.path(dir, "thumb.json"),
    auto_unbox = TRUE,
    pretty = TRUE,
    null = "null"
  )
  invisible(png)
}

#' Is a card's thumbnail still in step with its card?
#'
#' Compares the sidecar written by [card_thumbnail()] with the card as it is
#' now. A changed card or package function means the thumbnail must be
#' re-rendered; a newer data release only means it is out of date.
#'
#' @param card Path to the card file.
#' @param dir Thumbnail directory: the card's folder.
#' @param release The current data release date, or `NULL` to skip that check.
#' @param root The checkout root.
#' @param index The parsed `R/` functions (reused across cards by the style
#'   check).
#' @return A list: `status` (`"fresh"`, `"missing"`, `"stale_code"`,
#'   `"stale_r"`, `"stale_inputs"` or `"stale_data"`) and `changed` (the
#'   functions, or the `depends:` files, that changed).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' root <- write_card_project("naive-baseline")
#' card <- card_path("naive-baseline", root = root)
#' card_freshness(card, root = root)$status # no thumbnail yet
#' card_thumbnail(ggplot2::ggplot(), "naive-baseline", card = card, root = root)
#' card_freshness(card, root = root)$status
#' }
card_freshness <- function(
  card,
  dir = dirname(card),
  release = NULL,
  root = card_root(),
  index = read_function_index(root)
) {
  stopifnot(is.character(card), length(card) == 1L)
  side <- read_thumb_sidecar(dir)
  if (is.null(side)) {
    return(list(status = "missing", changed = character()))
  }
  now <- card_hashes(card, root = root, index = index)
  if (!identical(side$code_hash, now$code_hash)) {
    return(list(status = "stale_code", changed = character()))
  }
  was <- unlist(side$functions)
  is <- unlist(now$functions)
  fns <- union(names(was), names(is))
  changed <- fns[is.na(was[fns]) | is.na(is[fns]) | was[fns] != is[fns]]
  if (length(changed) > 0) {
    return(list(status = "stale_r", changed = sort(changed)))
  }
  was_in <- unlist(side$inputs)
  is_in <- unlist(now$inputs)
  files <- union(names(was_in), names(is_in))
  changed_in <- files[
    is.na(was_in[files]) | is.na(is_in[files]) | was_in[files] != is_in[files]
  ]
  if (length(changed_in) > 0) {
    return(list(status = "stale_inputs", changed = sort(changed_in)))
  }
  if (
    !is.null(release) && !identical(side$release, format(release, "%Y-%m-%d"))
  ) {
    return(list(status = "stale_data", changed = character()))
  }
  list(status = "fresh", changed = character())
}

#' Read a card's thumbnail sidecar
#'
#' @param dir The card's folder.
#' @return The parsed `thumb.json` (the hashes [card_thumbnail()] recorded),
#'   or `NULL` when the folder lacks `thumb.png` or `thumb.json`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' side <- read_thumb_sidecar(dirname(card_path("naive-baseline")))
#' side$release
#' }
read_thumb_sidecar <- function(dir) {
  png <- file.path(dir, "thumb.png")
  json <- file.path(dir, "thumb.json")
  if (!file.exists(png) || !file.exists(json)) {
    return(NULL)
  }
  jsonlite::read_json(json)
}

#' The interactive version of a card's figure
#'
#' A figure ggiraph cannot draw (an animation across seasons) is built as a
#' `plotly` widget and passed through as is.
#'
#' @param p The card's ggplot, with `ggiraph` interactive layers for hover,
#'   or a `plotly` htmlwidget.
#' @param width_svg,height_svg Figure size in inches.
#' @param ... Passed to [ggiraph::girafe()].
#' @return A `girafe` htmlwidget, or `p` when it is already a `plotly` one.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' p <- ggplot2::ggplot(
#'   tibble::tibble(group = c("Running back", "Linebacker"), share = c(0.5, 0.25)),
#'   ggplot2::aes(group, share, tooltip = share)
#' ) +
#'   ggiraph::geom_col_interactive() +
#'   theme_card()
#' class(card_interactive(p))
#' }
card_interactive <- function(p, width_svg = 11, height_svg = 6, ...) {
  if (inherits(p, "plotly")) {
    return(p)
  }
  rlang::check_installed("ggiraph")
  # The hover and tooltip styling the posts used.
  options <- list(
    ggiraph::opts_hover(
      css = "stroke:#111827;stroke-width:2.5px;filter:brightness(1.12);"
    ),
    ggiraph::opts_hover_inv(css = "opacity:0.45;"),
    ggiraph::opts_tooltip(
      css = "background:#111827;color:#fff;padding:6px 9px;border-radius:5px;font-weight:bold;font-size:15px;"
    ),
    ggiraph::opts_zoom(min = 1, max = 5),
    ggiraph::opts_toolbar(saveaspng = TRUE, position = "topright"),
    ggiraph::opts_sizing(rescale = TRUE)
  )
  ggiraph::girafe(
    ggobj = p,
    width_svg = width_svg,
    height_svg = height_svg,
    options = options,
    ...
  )
}
