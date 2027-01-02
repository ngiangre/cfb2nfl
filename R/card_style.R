# Mechanical checks of figure cards (feature F25), the card scaffold and the
# footer every card page shows. The checks run without loading the package
# (the post-style CI job sources the files), so they read the registries and
# R/ straight from the checkout.

card_status_values <- c("sketch", "investigation", "graduated")

# Shared helpers a card must call, never redefine (criterion 12).
card_shared_helpers <- c(
  "fmt",
  "pct",
  "wilson",
  "and_join",
  "team_color_values",
  "scale_fill_team",
  "scale_color_team",
  "theme_cfb2nfl",
  "theme_card",
  "card_caption"
)

#' An empty violations table
#'
#' Zero violations, with the columns every card check returns, so the
#' checks can bind their findings onto it.
#' @return A zero-row tibble with `file`, `line`, `rule`, `severity` and
#'   `message`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' no_violations()
#' }
no_violations <- function() {
  tibble::tibble(
    file = character(),
    line = integer(),
    rule = character(),
    severity = character(),
    message = character()
  )
}

#' Front matter of a `.qmd`
#'
#' The YAML between the opening `---` fences, parsed, and the line its body starts on.
#'
#' @param lines The file's lines.
#' @return A list with `meta` (the parsed front matter) and `body_start` (a
#'   line number), or `NULL` when the file does not open with front matter.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' card <- card_path("naive-baseline")
#' fm <- qmd_front_matter(readLines(card))
#' fm$meta$title
#' fm$body_start
#' }
qmd_front_matter <- function(lines) {
  fences <- which(lines == "---")
  if (length(fences) < 2L || fences[1] != 1L) {
    return(NULL)
  }
  list(
    meta = yaml::yaml.load(paste(lines[2:(fences[2] - 1L)], collapse = "\n")),
    body_start = fences[2] + 1L
  )
}

#' The card registries
#'
#' The approved tags (`Facet: value` from `inst/cards/tags.yml`, plus
#' `Question: <tag>` for every entry of `inst/cards/questions.yml`) and the
#' glossary of terms (`inst/cards/terms.yml`).
#'
#' @param root The project root.
#' @return A list: `tags` and `question_tags` (character vectors),
#'   `questions` (the parsed question entries), `terms` (the parsed
#'   glossary, named by term) and `label_dicts` (each forecast question's
#'   label dict, parsed, named by its path; `NULL` when missing).
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' vocab <- read_card_vocabulary(card_root())
#' head(vocab$tags)
#' head(names(vocab$terms))
#' }
read_card_vocabulary <- function(root) {
  facets <- yaml::read_yaml(file.path(root, "inst", "cards", "tags.yml"))
  questions <- yaml::read_yaml(file.path(
    root,
    "inst",
    "cards",
    "questions.yml"
  ))
  terms_path <- file.path(root, "inst", "cards", "terms.yml")
  # The dicts the forecast questions name for their outcome's label.
  labels <- unique(unlist(lapply(questions, \(q) q$outcome$label)))
  list(
    tags = unlist(lapply(names(facets), \(f) paste0(f, ": ", facets[[f]]))),
    questions = questions,
    question_tags = paste0("Question: ", vapply(questions, \(q) q$tag, "")),
    terms = if (file.exists(terms_path)) {
      yaml::read_yaml(terms_path)
    } else {
      list()
    },
    label_dicts = stats::setNames(
      lapply(labels, \(l) {
        path <- file.path(root, l)
        if (file.exists(path)) yaml::read_yaml(path) else NULL
      }),
      labels
    )
  )
}

#' Feature ids in the feature list
#'
#' The `Fnn` ids of `product/features.md`'s `### Fnn ...` headings, which a card's follow-ups may link to.
#'
#' @param root The project root.
#' @return A character vector of feature ids.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' read_feature_ids(card_root())
#' }
read_feature_ids <- function(root) {
  lines <- readLines(file.path(root, "product", "features.md"), warn = FALSE)
  sub("^### (F[0-9]+) .*", "\\1", grep("^### F[0-9]+ ", lines, value = TRUE))
}

#' Check the forecast questions carry a complete six-part spec
#'
#' Every `forecast:` entry in `inst/cards/questions.yml` must carry its six
#' parts (unit, origin and horizon, risk set, outcome, information set,
#' evaluation, decision 0058); its `outcome` part must name a column its
#' label dict defines (so the spec follows data-model renames); and at least
#' one card must carry the question's tag (decision 0058 item 8). Run by
#' [check_cards_style()], so the post-style CI job covers it.
#'
#' @param root The checkout root.
#' @param vocab The registries, built from `root` if not given.
#' @return A tibble with one row per violation: `file`, `line` (`NA`; the
#'   rules are registry-level), `rule`, `severity` (`error`) and `message`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' check_forecast_specs(card_root())
#' }
check_forecast_specs <- function(
  root = card_root(),
  vocab = read_card_vocabulary(root)
) {
  forecast_spec_parts <- c(
    "unit",
    "origin_horizon",
    "risk_set",
    "outcome",
    "information_set",
    "evaluation"
  )
  # flag() appends to this environment rather than `<<-` into the caller.
  found <- new.env(parent = emptyenv())
  found$rows <- list()
  flag <- function(rule, message) {
    found$rows[[length(found$rows) + 1L]] <- tibble::tibble(
      file = "questions.yml",
      line = NA_integer_,
      rule = rule,
      severity = "error",
      message = message
    )
  }
  cards <- card_paths(root)
  card_tags <- unlist(lapply(cards, \(f) {
    fm <- qmd_front_matter(read_card_lines(f))
    if (is.null(fm)) {
      character()
    } else {
      grep("^Question: ", unlist(fm$meta$categories), value = TRUE)
    }
  }))
  for (q in Filter(\(q) !is.null(q$forecast), vocab$questions)) {
    for (part in setdiff(forecast_spec_parts, names(q))) {
      flag(
        "forecast_part",
        paste0(
          "Question \"",
          q$tag,
          "\" lacks its ",
          gsub("_", " ", part),
          " part (decision 0058)."
        )
      )
    }
    column <- q$outcome$column %||% ""
    label <- q$outcome$label %||% ""
    if (!nzchar(column) || !nzchar(label)) {
      flag(
        "forecast_outcome",
        paste0(
          "Question \"",
          q$tag,
          "\": the outcome part names a column and the dict defining it."
        )
      )
    } else {
      dict <- vocab$label_dicts[[label]]
      cols <- vapply(dict$columns %||% list(), \(c) c$name %||% "", "")
      if (is.null(dict)) {
        flag(
          "forecast_outcome",
          paste0(
            "Question \"",
            q$tag,
            "\": its label dict ",
            label,
            " is missing."
          )
        )
      } else if (!column %in% cols) {
        flag(
          "forecast_outcome",
          paste0(
            "Question \"",
            q$tag,
            "\": outcome column ",
            column,
            " is not defined in ",
            label,
            "."
          )
        )
      }
    }
    if (!paste0("Question: ", q$tag) %in% card_tags) {
      flag(
        "forecast_card",
        paste0(
          "Question \"",
          q$tag,
          "\" has no card carrying its tag (decision 0058 item 8)."
        )
      )
    }
  }
  dplyr::bind_rows(no_violations(), found$rows)
}

#' Which lines are R chunk code
#'
#' `TRUE` for each line that is an R chunk fence or inside one.
#'
#' @param lines A file's lines.
#' @return A logical vector the length of `lines`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' chunk_lines(c("Some text", "```{r}", "x <- 1", "```", "More text"))
#' }
chunk_lines <- function(lines) {
  open <- grepl("^\\s*```+\\s*\\{r", lines)
  close <- grepl("^\\s*```+\\s*$", lines)
  inside <- FALSE
  out <- logical(length(lines))
  for (i in seq_along(lines)) {
    if (!inside && open[i]) {
      inside <- TRUE
      out[i] <- TRUE
    } else if (inside) {
      out[i] <- TRUE
      if (close[i]) inside <- FALSE
    }
  }
  out
}

#' Count `kable()` calls missing an argument
#'
#' Walks an expression for `kable()` and `knitr::kable()` calls that leave out `arg`; cards must caption their tables and name their columns.
#'
#' @param x An expression or call.
#' @param arg The argument name, e.g. `"caption"`.
#' @return A single integer: how many such calls lack `arg`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' code <- parse(text = "knitr::kable(d, caption = 'Toy'); kable(e)")
#' n_kable_without(code, "caption")
#' }
n_kable_without <- function(x, arg) {
  if (is.expression(x)) {
    return(sum(vapply(as.list(x), n_kable_without, integer(1), arg = arg)))
  }
  if (!is.call(x)) {
    return(0L)
  }
  fn <- x[[1]]
  is_kable <- identical(fn, as.name("kable")) ||
    (is.call(fn) &&
      identical(fn[[1]], as.name("::")) &&
      identical(fn[[3]], as.name("kable")))
  n <- as.integer(is_kable && !arg %in% names(as.list(x)))
  for (j in seq_along(x)[-1]) {
    if (!identical(x[[j]], quote(expr = ))) {
      n <- n + n_kable_without(x[[j]], arg)
    }
  }
  n
}

#' String constants inside an expression
#'
#' Every literal string anywhere in a call, so `paste("Top 10", y)` yields `"Top 10"`: the text a figure shows that a card typed by hand.
#'
#' @param x An expression or call.
#' @return A character vector of the literal strings, in order.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' string_constants(quote(paste("Top", 10, "schools in", fmt(n), "seasons")))
#' }
string_constants <- function(x) {
  if (is.character(x)) {
    return(x)
  }
  if (!is.call(x)) {
    return(character())
  }
  unlist(lapply(as.list(x)[-1], function(a) {
    if (identical(a, quote(expr = ))) character() else string_constants(a)
  }))
}

#' The function a call names
#'
#' Without its `pkg::` prefix, so `ggplot2::labs()` and `labs()` are the same call to the style checks.
#'
#' @param x A call.
#' @return A single string: the function name, or `""` when the call's head
#'   is not a name.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' call_name(quote(ggplot2::labs(title = "x")))
#' call_name(quote(f(1)(2)))
#' }
call_name <- function(x) {
  fn <- x[[1]]
  if (is.call(fn) && identical(fn[[1]], as.name("::"))) {
    fn <- fn[[3]]
  }
  if (is.name(fn)) as.character(fn) else ""
}

#' The text a card's figures and tables show
#'
#' Titles and subtitles (from `labs()` and `ggtitle()`), every `labs()`
#' label, and `kable()` `col.names`, so the style check can look for typed
#' numbers and column names.
#'
#' @param x An expression or call.
#' @param out The text collected so far (used when it recurses).
#' @return A list of character vectors: `titles`, `labels` and `headers`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' code <- parse(
#'   text = paste(
#'     "p + ggplot2::labs(title = 'Drafted share', x = 'Position group')",
#'     "knitr::kable(d, col.names = c('Group', 'Share'))",
#'     sep = ";"
#'   )
#' )
#' str(figure_text(code))
#' }
figure_text <- function(
  x,
  out = list(titles = character(), labels = character(), headers = character())
) {
  if (is.expression(x)) {
    for (e in as.list(x)) {
      out <- figure_text(e, out)
    }
    return(out)
  }
  if (!is.call(x)) {
    return(out)
  }
  args <- as.list(x)[-1]
  nms <- names(args) %||% rep("", length(args))
  fn <- call_name(x)
  if (fn == "labs") {
    label_args <- c(
      "x",
      "y",
      "title",
      "subtitle",
      "fill",
      "colour",
      "color",
      "caption",
      "size",
      "shape",
      "linetype",
      "alpha"
    )
    for (j in which(nms %in% label_args)) {
      txt <- string_constants(args[[j]])
      out$labels <- c(out$labels, txt)
      if (nms[j] %in% c("title", "subtitle")) {
        out$titles <- c(out$titles, txt)
      }
    }
  } else if (fn == "ggtitle") {
    first <- seq_along(args) == 1L & nms == ""
    for (j in which(nms %in% c("label", "subtitle") | first)) {
      txt <- string_constants(args[[j]])
      out$titles <- c(out$titles, txt)
      out$labels <- c(out$labels, txt)
    }
  } else if (fn == "kable" && "col.names" %in% nms) {
    out$headers <- c(
      out$headers,
      string_constants(args[[which(nms == "col.names")[1]]])
    )
  }
  for (a in args) {
    if (!identical(a, quote(expr = ))) {
      out <- figure_text(a, out)
    }
  }
  out
}

#' Check one figure card against the mechanical card rules
#'
#' Reads a card's `vignettes/cards/<id>/index.qmd` and reports every rule it breaks: the
#' front matter (a question as the title, the thumbnail path for its id,
#' searchable alt text, a status, `graduated_to` once graduated), approved
#' and registered tags, glossary terms, follow-ups linked to a question or a feature, a
#' thumbnail that is present and fresh, an interactive figure, the release
#' date drawn in, data read from `cfb2nfl.duckdb`, figure text with no typed
#' numbers or column names, captioned tables with reader-facing headers, no
#' narrative prose, no redefined shared helper, the footer chunk printed as
#' markdown, no stock palette that reuses the outcome colours, and no em
#' dashes or pie charts. A newer data release than the thumbnail's is a `note`; everything
#' else is an `error`.
#'
#' @param path Path to a card `.qmd` file.
#' @param root The checkout root (registries, `R/`, thumbnails).
#' @param release The current data release date, or `NULL` to skip that check.
#' @param vocab,features,index Registries and parsed `R/` functions, built
#'   from `root` if not given (reused across cards by [check_cards_style()]).
#' @return A tibble with one row per violation: `file`, `line` (`NA` for
#'   whole-file rules), `rule`, `severity` and `message`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' root <- write_card_project("naive-baseline")
#' card <- card_path("naive-baseline", root = root)
#' # Only the thumbnail is missing; the copy has no rendered figure.
#' check_card_style(card, root = root)[c("rule", "message")]
#' # A title that is not a question breaks a rule.
#' lines <- readLines(card)
#' lines[2] <- "title: \"Naive baseline\""
#' writeLines(lines, card)
#' check_card_style(card, root = root)[c("rule", "message")]
#' }
check_card_style <- function(
  path,
  root = card_root(),
  release = NULL,
  vocab = read_card_vocabulary(root),
  features = read_feature_ids(root),
  index = read_function_index(root)
) {
  lines <- read_card_lines(path, encoding = "UTF-8")
  id <- basename(dirname(path))
  fm <- qmd_front_matter(lines)
  if (is.null(fm)) {
    found <- card_violation(
      "front_matter",
      "No YAML front matter at the top of the file."
    )
  } else {
    body <- seq_along(lines) >= fm$body_start
    in_chunk <- body & chunk_lines(lines)
    code_rows <- which(in_chunk & !grepl("^\\s*```", lines))
    found <- dplyr::bind_rows(
      card_front_matter_violations(fm$meta, id, vocab, features),
      card_code_violations(lines[code_rows], path, id, root, release, index),
      card_expression_violations(lines[code_rows], code_rows),
      card_layout_violations(lines, body, in_chunk)
    )
  }
  dplyr::bind_rows(no_violations(), found) |>
    dplyr::mutate(file = file.path("cards", id, "index.qmd"))
}

#' One card-rule violation
#'
#' @param rule Rule id.
#' @param message What to fix.
#' @param line Line number, or `NA` for a whole-file rule.
#' @param severity `"error"` or `"note"`.
#' @return A tibble with `line`, `rule`, `severity` and `message`; one row,
#'   or as many as `line` (zero for `integer()`).
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' card_violation("em_dash", "No em dashes.", 12L)
#' }
card_violation <- function(
  rule,
  message,
  line = NA_integer_,
  severity = "error"
) {
  tibble::tibble(
    line = as.integer(line),
    rule = rule,
    severity = severity,
    message = message
  )
}

#' Front-matter, tag and follow-up violations of a card
#'
#' @param meta Parsed YAML front matter (from [qmd_front_matter()]).
#' @param id The card id (its folder's name).
#' @param vocab Card registries ([read_card_vocabulary()]).
#' @param features Registered feature ids ([read_feature_ids()]).
#' @return Violations as from [card_violation()].
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' meta <- list(title = "Naive baseline", status = "sketch")
#' card_front_matter_violations(
#'   meta,
#'   "naive-baseline",
#'   read_card_vocabulary(card_root()),
#'   read_feature_ids(card_root())
#' )
#' }
card_front_matter_violations <- function(meta, id, vocab, features) {
  alt <- meta[["image-alt"]] %||% ""
  tags <- unlist(meta$categories)
  q_tags <- grep("^Question: ", tags, value = TRUE)
  links <- vapply(meta$followups, \(f) f$link %||% "", "")
  bad_links <- meta$followups[
    !(links %in% vocab$question_tags | links %in% features)
  ]
  dplyr::bind_rows(
    if (!grepl("[?]$", meta$title %||% "")) {
      card_violation(
        "title",
        "`title:` must be the card's question, ending in `?`."
      )
    },
    if (!identical(meta$image, "thumb.png")) {
      card_violation(
        "image",
        "`image:` must be `thumb.png`, the thumbnail beside the card."
      )
    },
    if (length(strsplit(trimws(alt), "\\s+")[[1]]) < 8L) {
      card_violation(
        "image_alt",
        "`image-alt:` must describe the figure in words (8 or more); search reads it."
      )
    },
    if (!isTRUE(meta$status %in% card_status_values)) {
      card_violation(
        "status",
        "`status:` must be sketch, investigation or graduated."
      )
    },
    if (
      identical(meta$status, "graduated") && !nzchar(meta$graduated_to %||% "")
    ) {
      card_violation(
        "graduated_to",
        "A graduated card names where it went in `graduated_to:`."
      )
    },
    card_violation(
      "question_tag",
      paste0(
        "`",
        setdiff(q_tags, vocab$question_tags),
        "` has no entry in inst/cards/questions.yml.",
        recycle0 = TRUE
      )
    ),
    card_violation(
      "tags",
      paste0(
        "`",
        setdiff(setdiff(tags, q_tags), vocab$tags),
        "` is not an approved tag (inst/cards/tags.yml).",
        recycle0 = TRUE
      )
    ),
    card_violation(
      "terms",
      paste0(
        "Term `",
        setdiff(unlist(meta$terms), names(vocab$terms)),
        "` is not in the glossary (inst/cards/terms.yml).",
        recycle0 = TRUE
      )
    ),
    card_violation(
      "followup_link",
      vapply(
        bad_links,
        \(f) {
          paste0(
            "Follow-up \"",
            f$text %||% f,
            "\" must link to a registered `Question: <tag>` or a feature id."
          )
        },
        ""
      )
    )
  )
}

#' Required-call and thumbnail violations of a card's code
#'
#' @param code The card's code lines (chunk fences removed).
#' @param path Path to the card `.qmd`.
#' @param id The card id.
#' @param root The checkout root.
#' @param release The current data release date, or `NULL`.
#' @param index Parsed `R/` functions ([read_function_index()]).
#' @return Violations as from [card_violation()].
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' card_code_violations(
#'   "x <- 1",
#'   "cards/x/index.qmd",
#'   "x",
#'   card_root(),
#'   NULL,
#'   list()
#' )
#' }
card_code_violations <- function(code, path, id, root, release, index) {
  code_text <- paste(code, collapse = "\n")
  calls <- function(fn) grepl(fn, code_text, fixed = TRUE)
  has_thumb <- calls("card_thumbnail(")
  dplyr::bind_rows(
    if (!has_thumb) {
      card_violation(
        "no_figure",
        "A card saves its figure with `card_thumbnail()`; no card is only a table."
      )
    },
    if (!calls("card_interactive(")) {
      card_violation(
        "no_interactive",
        "Show the interactive figure with `card_interactive()`."
      )
    },
    if (!calls("card_caption(")) {
      card_violation(
        "release_date",
        "Draw the source and data release into the figure with `card_caption()`."
      )
    },
    if (!calls("cfb2nfl.duckdb")) {
      card_violation(
        "duckdb",
        "Read the data from `cfb2nfl.duckdb` in the visible setup code."
      )
    },
    if (has_thumb) {
      card_thumbnail_violation(card_freshness(
        path,
        release = release,
        index = index
      ))
    }
  )
}

#' Thumbnail violation from a card's freshness
#'
#' @param fresh A [card_freshness()] result: `status` and `changed`.
#' @return Violations as from [card_violation()]: none when fresh, a `note`
#'   for a newer data release, else an `error`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' card_thumbnail_violation(list(status = "missing", changed = character()))
#' }
card_thumbnail_violation <- function(fresh) {
  msg <- switch(
    fresh$status,
    missing = "No thumbnail; render the card to save it.",
    stale_code = "The card's code changed since its thumbnail was saved; re-render it.",
    stale_r = paste0(
      "R functions changed since the thumbnail was saved (",
      and_join(fresh$changed),
      "); re-render it."
    ),
    stale_inputs = paste0(
      "A file the card depends on changed (",
      paste(fresh$changed, collapse = ", "),
      "); re-render it."
    ),
    stale_data = "A newer data release is out; re-render the card to update its thumbnail.",
    NULL
  )
  if (is.null(msg)) {
    return(NULL)
  }
  severity <- if (fresh$status == "stale_data") "note" else "error"
  card_violation("thumbnail", msg, severity = severity)
}

#' Line and parsed-expression violations of a card's code
#'
#' Per line: a redefined shared helper, a stock palette that reuses the
#' outcome colours, a pie chart. Over the parsed code: uncaptioned or
#' unheaded `kable()` tables, typed numbers in titles and column names in
#' figure or table text.
#'
#' @param code The card's code lines (chunk fences removed).
#' @param code_rows Each code line's line number in the file.
#' @return Violations as from [card_violation()].
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' card_expression_violations("ggplot2::coord_polar()", 10L)
#' }
card_expression_violations <- function(code, code_rows) {
  helper_def <- paste0(
    "^\\s*(",
    paste(card_shared_helpers, collapse = "|"),
    ")\\s*(<-|=)\\s*function"
  )
  # Viridis and the qualitative ColorBrewer sets reuse drafted green,
  # undrafted purple or quarterback orange; sequential sets are fine.
  stock <- "viridis|scale_(colour|color|fill)_brewer\\([^)]*(Dark2|Paired|Set1|Set2|Set3|Accent|Pastel1|Pastel2)"
  # Amber reads as the quarterback orange on every card.
  amber <- "(?i)#(b45309|f59e0b|d97706|fbbf24|f97316)\\b"
  per_line <- lapply(seq_along(code), \(k) {
    dplyr::bind_rows(
      if (grepl(helper_def, code[k])) {
        card_violation(
          "helper_redefined",
          "This redefines a shared helper in R/; call it instead.",
          code_rows[k]
        )
      },
      if (grepl(stock, code[k]) || grepl(amber, code[k], perl = TRUE)) {
        card_violation(
          "palette",
          "Stock palette that reuses the outcome colours; use position_palette(), the team scales or greys.",
          code_rows[k]
        )
      },
      if (grepl("coord_polar|\\bpie\\(", code[k])) {
        card_violation(
          "pie_chart",
          "No pie charts; use ordered horizontal bars.",
          code_rows[k]
        )
      }
    )
  })
  exprs <- tryCatch(parse(text = code, keep.source = FALSE), error = \(e) NULL)
  dplyr::bind_rows(per_line, card_figure_text_violations(exprs))
}

#' Table and figure-text violations of parsed card code
#'
#' @param exprs Parsed card code, or `NULL` when it does not parse (no
#'   violations).
#' @return Violations as from [card_violation()].
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' card_figure_text_violations(parse(text = "knitr::kable(x)"))
#' }
card_figure_text_violations <- function(exprs) {
  if (is.null(exprs)) {
    return(NULL)
  }
  # Walk the parsed calls, so text built with paste() or ggtitle() and
  # kable() headers are read too.
  text <- figure_text(exprs)
  column_like <- "\\b[a-z][a-z0-9]*_[a-z0-9_]+\\b"
  dplyr::bind_rows(
    if (n_kable_without(exprs, "caption") > 0L) {
      card_violation("kable_caption", "Every `kable()` needs a `caption`.")
    },
    if (n_kable_without(exprs, "col.names") > 0L) {
      card_violation(
        "column_name",
        "Give every `kable()` reader-facing headers with `col.names`."
      )
    },
    if (any(grepl("[0-9]", text$titles))) {
      card_violation(
        "numeric_title",
        "A number in a figure title or subtitle is typed in; compute it from the data."
      )
    },
    if (any(grepl(column_like, c(text$labels, text$headers)))) {
      card_violation(
        "column_name",
        "Figure or table text shows a column name; use a reader-facing label."
      )
    }
  )
}

#' Footer, prose and em-dash violations of a card
#'
#' @param lines The card's lines.
#' @param body Logical per line: after the front matter.
#' @param in_chunk Logical per line: inside a code chunk.
#' @return Violations as from [card_violation()].
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' lines <- c("---", "title: x?", "---", "Some prose.")
#' card_layout_violations(lines, seq_along(lines) > 3, rep(FALSE, 4))
#' }
card_layout_violations <- function(lines, body, in_chunk) {
  allowed <- grepl("^\\s*$|^#{1,6}\\s|^\\s*[-*+]\\s|^:::|^<!--", lines)
  dplyr::bind_rows(
    if (!card_has_footer(lines, body)) {
      card_violation(
        "footer",
        "End with the template's footer chunk: `#| output: asis` and `cat(card_footer())`."
      )
    },
    card_violation(
      "prose",
      "Cards carry no narrative prose; move it into the figure, its caption or a table.",
      which(body & !in_chunk & !allowed)
    ),
    card_violation(
      "em_dash",
      "No em dashes.",
      grep("\u2014", lines, fixed = TRUE)
    )
  )
}

#' Does a card end with the footer chunk printed as markdown?
#'
#' `card_footer()` returns markdown, so its chunk must set `output: asis`;
#' an unclosed chunk runs to the end of the file and can't be the footer.
#'
#' @param lines The card's lines.
#' @param body Logical per line: after the front matter.
#' @return `TRUE` or `FALSE`.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' lines <- c("```{r}", "#| output: asis", "cat(card_footer())", "```")
#' card_has_footer(lines, rep(TRUE, 4))
#' }
card_has_footer <- function(lines, body) {
  starts <- which(body & grepl("^\\s*```+\\s*\\{r", lines))
  footer_ok <- FALSE
  for (st in starts) {
    end <- st + which(grepl("^\\s*```+\\s*$", lines[-seq_len(st)]))[1]
    unclosed <- is.na(end)
    if (unclosed) {
      end <- length(lines)
    }
    chunk <- lines[st:end]
    if (any(grepl("card_footer(", chunk, fixed = TRUE))) {
      footer_ok <- !unclosed && any(grepl("^#\\|\\s*output:\\s*asis", chunk))
    }
  }
  footer_ok
}

#' Check every figure card
#'
#' Runs [check_card_style()] over every card (`vignettes/cards/*/index.qmd`), checks that no
#' card recorded in the migration ledger (`inst/cards/migration.yml`) was
#' renamed or deleted without an `aliases:` entry pointing its old page at a
#' card, and runs [check_forecast_specs()] over the forecast questions.
#'
#' @param root The checkout root.
#' @param release The current data release date, or `NULL`.
#' @return A tibble, one row per violation across every
#'   card (plus any published card that has vanished without
#'   an alias), with `file`, `line`, `rule`, `severity` and `message`; zero
#'   rows when every card passes.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' # A copy holding one card: its only violation is the missing thumbnail.
#' check_cards_style(write_card_project("naive-baseline"))[c("file", "rule")]
#' }
check_cards_style <- function(root = card_root(), release = NULL) {
  cards <- card_paths(root)
  vocab <- read_card_vocabulary(root)
  features <- read_feature_ids(root)
  index <- read_function_index(root)
  out <- lapply(
    cards,
    check_card_style,
    root = root,
    release = release,
    vocab = vocab,
    features = features,
    index = index
  )
  published <- read_card_ledger(root)
  if (length(published)) {
    ids <- basename(dirname(cards))
    aliases <- unlist(lapply(cards, \(f) {
      qmd_front_matter(read_card_lines(f))$meta$aliases
    }))
    for (p in setdiff(published, ids)) {
      if (!paste0("../../card-", p, ".html") %in% aliases) {
        out[[length(out) + 1L]] <- tibble::tibble(
          file = "migration.yml",
          line = NA_integer_,
          rule = "published_card",
          severity = "error",
          message = paste0(
            "Published card `",
            p,
            "` is gone; add `aliases: [../../card-",
            p,
            ".html]` to the card that replaced it."
          )
        )
      }
    }
  }
  out[[length(out) + 1L]] <- check_forecast_specs(root = root, vocab = vocab)
  dplyr::bind_rows(no_violations(), out)
}

#' Read the published card ids from the migration ledger
#'
#' @param root The checkout root.
#' @return The card ids `inst/cards/migration.yml` records as published
#'   (each must still resolve), or an empty vector when there is no ledger.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' head(read_card_ledger(card_root()))
#' }
read_card_ledger <- function(root = card_root()) {
  path <- file.path(root, "inst", "cards", "migration.yml")
  if (!file.exists(path)) {
    return(character())
  }
  unique(unlist(lapply(yaml::read_yaml(path), \(e) e$card)))
}

#' Start a new figure card
#'
#' Copies `vignettes/_card-template.qmd` to `vignettes/cards/<id>/index.qmd` with the
#' id filled in and `status: sketch`.
#'
#' @param id The card id: lowercase words joined by hyphens. It becomes the
#'   card's permanent URL, so choose it once.
#' @param question The card's question (its title).
#' @param root The checkout root.
#' @return The new card's path, invisibly.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' root <- write_card_project("naive-baseline")
#' path <- new_card(
#'   "rated-recruits",
#'   "How many recruits were rated?",
#'   root = root
#' )
#' head(readLines(path), 3)
#' }
new_card <- function(
  id,
  question = "What does this figure ask?",
  root = card_root()
) {
  if (!grepl("^[a-z0-9]+(-[a-z0-9]+)*$", id)) {
    cli::cli_abort(
      "A card id is lowercase words joined by hyphens, not {.val {id}}."
    )
  }
  path <- card_path(id, root = root)
  if (file.exists(path)) {
    cli::cli_abort("{.path {path}} already exists.")
  }
  template <- readLines(
    file.path(root, "vignettes", "_card-template.qmd"),
    warn = FALSE
  )
  template <- gsub("{{id}}", id, template, fixed = TRUE)
  template <- gsub("{{question}}", question, template, fixed = TRUE)
  dir.create(dirname(path), recursive = TRUE)
  writeLines(template, path)
  cli::cli_alert_success("Created {.path {path}}.")
  invisible(path)
}

#' The footer of a card page
#'
#' Markdown for the bottom of a card: the data release it was rendered from,
#' the definitions of the terms it uses (`terms:`, from the glossary), the
#' status of each question it serves (with the reason when a question is
#' not answerable), its follow-ups linked to the question's cards on the
#' Investigations wall or to the feature that tracks them, and where the card
#' graduated to. Print it from an `output: asis` chunk with `cat()`.
#'
#' @param card Path to the card (defaults to the card being rendered).
#' @param root The checkout root.
#' @return One markdown string.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' card <- card_path("naive-baseline")
#' # The footer dates the data release, so it needs the downloaded data/ stamp.
#' if (file.exists(file.path(card_root(), "data", ".release-date"))) {
#'   cat(card_footer(card))
#' }
#' }
card_footer <- function(card = card_source(root = root), root = card_root()) {
  meta <- qmd_front_matter(read_card_lines(card))$meta
  vocab <- read_card_vocabulary(root)
  wall_link <- function(tag) {
    paste0(
      "../../investigations.html#category=",
      utils::URLencode(tag, reserved = TRUE)
    )
  }
  out <- paste0(
    "Data release ",
    format(data_release_date(file.path(root, "data")), "%Y-%m-%d"),
    "."
  )
  q_tags <- grep("^Question: ", unlist(meta$categories), value = TRUE)
  for (t in q_tags) {
    q <- vocab$questions[[match(t, vocab$question_tags)]]
    line <- paste0("- [", q$question, "](", wall_link(t), "): ", q$status)
    if (identical(q$status, "not answerable") && nzchar(q$reason %||% "")) {
      line <- paste0(line, ". ", q$reason)
    }
    out <- c(out, "", "**Question**", "", line)
  }
  terms <- vocab$terms[intersect(unlist(meta$terms), names(vocab$terms))]
  if (length(terms) > 0L) {
    defs <- vapply(
      terms,
      \(t) paste0("- **", t$label, ":** ", t$definition),
      ""
    )
    out <- c(out, "", "**Terms**", "", defs)
  }
  if (length(meta$followups) > 0L) {
    links <- vapply(
      meta$followups,
      function(f) {
        target <- if (startsWith(f$link, "Question: ")) {
          wall_link(f$link)
        } else {
          "https://github.com/ngiangre/cfb2nfl/blob/main/product/features.md"
        }
        paste0("- [", f$text, "](", target, ")")
      },
      ""
    )
    out <- c(out, "", "**Follow-ups**", "", links)
  }
  if (nzchar(meta$graduated_to %||% "")) {
    out <- c(
      out,
      "",
      paste0(
        "Graduated to [",
        meta$graduated_to,
        "](../../",
        meta$graduated_to,
        ")."
      )
    )
  }
  paste(out, collapse = "\n")
}
