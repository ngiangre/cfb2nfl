# Every man page carries an example that runs (decision 0055). Examples sit in
# \dontrun{} for altdoc, so R CMD check skips them; this test runs them all.
# Guarded examples (live API, published data) see no key and no data/ here,
# so their guard is FALSE and they cost nothing.

# Layers whose examples land in a later batch of issue #165; shrinks to empty.
pending_layers <- c(
  "features stage",
  "outcomes stage",
  "model stage",
  "contracts",
  "audit",
  "explorer assets",
  "card helpers",
  "app modules",
  "developer tools"
)

# Functions with no man page yet, documented in a later batch of issue #165;
# shrinks to empty.
undocumented_pending <- c(
  "app_data",
  "app_dict",
  "app_server",
  "app_sys",
  "app_theme",
  "app_ui",
  "box_scores_list_many_players",
  "call_name",
  "card_hashes",
  "card_vocabulary",
  "chunk_lines",
  "classify_absence",
  "disable_autoreload",
  "dt_ajax_handler",
  "dt_sql",
  "erd_asset",
  "erd_key_namespace",
  "erd_legend",
  "erd_network",
  "erd_node_title",
  "explorer_percentile",
  "explorer_round_outcome",
  "feature_ids",
  "figure_text",
  "filter_clause",
  "fmt_value",
  "funnel_population",
  "game_def_td",
  "game_off_td",
  "game_spot_at_snap",
  "header_html",
  "json_rows",
  "last_known",
  "like_clause",
  "log_role",
  "max_or_na",
  "min_or_na",
  "mod_erd_server",
  "mod_erd_ui",
  "mod_querychat_server",
  "mod_querychat_ui",
  "mod_table_browser_server",
  "mod_table_browser_ui",
  "mode_chr",
  "n_kable_without",
  "na_counts",
  "na_profile",
  "name_surname",
  "no_violations",
  "parse_erd_mermaid",
  "paste_hometown",
  "player_season_universe",
  "plays_cover_played_weeks",
  "print.cfb_dossier",
  "qmd_front_matter",
  "querychat_setup",
  "r_function_index",
  "range_clause",
  "reporting_hover",
  "reporting_z_colours",
  "select_clause",
  "sql_like_escape",
  "stats_positions",
  "string_constants",
  "transfer_direction_levels",
  "transfer_tier_levels"
)

rd_pages <- function() {
  root <- test_path("..", "..")
  db <- if (dir.exists(file.path(root, "man"))) {
    tools::Rd_db(dir = root)
  } else {
    tools::Rd_db("cfb2nfl")
  }
  names(db) <- tools::file_path_sans_ext(basename(names(db)))
  db
}

rd_layer <- function(rd) {
  paste(tools:::.Rd_get_metadata(rd, "concept"), collapse = " ")
}

rd_example_code <- function(rd) {
  out <- withr::local_tempfile(fileext = ".R")
  tools::Rd2ex(rd, out, commentDontrun = FALSE, commentDonttest = FALSE)
  if (file.exists(out)) readLines(out, warn = FALSE) else character()
}

test_that("every man page outside the pending layers has an example", {
  db <- rd_pages()
  layers <- vapply(db, rd_layer, "")
  has_example <- vapply(db, \(rd) length(rd_example_code(rd)) > 0, TRUE)
  missing <- names(db)[!has_example & !layers %in% pending_layers]
  expect(
    length(missing) == 0,
    paste("Man pages with no example:", paste(missing, collapse = ", "))
  )
})

# The \\usage body as R code: drop the "\\usage{" ... "}" wrapper and write
# S3 methods as plain calls.
rd_usage_text <- function(usage) {
  parts <- as.character(usage)
  text <- paste(parts[-c(1, 2, length(parts))], collapse = "")
  gsub("\\\\method\\{([^}]*)\\}\\{([^}]*)\\}", "\\1.\\2", text)
}

# Argument names in a page's \usage (R CMD check skips internal pages).
rd_usage_args <- function(rd) {
  usage <- tools:::.Rd_get_section(rd, "usage")
  if (!length(usage)) {
    return(character())
  }
  text <- rd_usage_text(usage)
  text <- gsub("\\\\method\\{([^}]*)\\}\\{([^}]*)\\}", "\\1.\\2", text)
  exprs <- tryCatch(parse(text = text), error = function(e) expression())
  args <- unlist(lapply(exprs, function(e) {
    if (!is.call(e)) {
      return(character())
    }
    if (identical(e[[1]], as.name("<-"))) {
      return(character())
    }
    a <- as.list(e)[-1]
    nm <- names(a) %||% rep("", length(a))
    ifelse(nzchar(nm), nm, vapply(a, \(x) paste(deparse(x), collapse = ""), ""))
  }))
  unique(args)
}

rd_usage_has_call <- function(rd) {
  text <- rd_usage_text(tools:::.Rd_get_section(rd, "usage"))
  text <- gsub("\\\\method\\{([^}]*)\\}\\{([^}]*)\\}", "\\1.\\2", text)
  exprs <- tryCatch(parse(text = text), error = function(e) expression())
  any(vapply(exprs, is.call, TRUE))
}

rd_argument_names <- function(rd) {
  items <- tools:::.Rd_get_argument_names(rd)
  trimws(unlist(strsplit(items, ",")))
}

test_that("every man page outside the pending layers is fully documented", {
  db <- rd_pages()
  layers <- vapply(db, rd_layer, "")
  problems <- character()
  for (page in names(db)[!layers %in% pending_layers]) {
    rd <- db[[page]]
    has <- function(section) length(tools:::.Rd_get_section(rd, section)) > 0
    if (!nzchar(layers[[page]])) {
      problems <- c(problems, paste0(page, ": no @family"))
    }
    if (!has("description")) {
      problems <- c(problems, paste0(page, ": no description"))
    }
    if (rd_usage_has_call(rd) && !has("value")) {
      problems <- c(problems, paste0(page, ": no @return"))
    }
    wide <- sum(nchar(rd_example_code(rd)) > 100)
    if (wide) {
      problems <- c(
        problems,
        paste0(page, ": ", wide, " example line(s) over 100 characters")
      )
    }
    undocumented <- setdiff(rd_usage_args(rd), rd_argument_names(rd))
    if (length(undocumented)) {
      problems <- c(
        problems,
        paste0(page, ": no @param for ", paste(undocumented, collapse = ", "))
      )
    }
  }
  expect(length(problems) == 0, paste(problems, collapse = "\n"))
})

test_that("every example runs without error, offline and without data", {
  db <- rd_pages()
  withr::local_envvar(CFBD_API_KEY = "")
  withr::local_dir(withr::local_tempdir())
  ns <- asNamespace("cfb2nfl")
  timings <- c()
  failures <- c()
  for (page in names(db)) {
    code <- rd_example_code(db[[page]])
    if (!length(code)) {
      next
    }
    started <- proc.time()[["elapsed"]]
    err <- tryCatch(
      {
        utils::capture.output(
          utils::capture.output(
            suppressWarnings(suppressMessages(
              eval(parse(text = code), envir = new.env(parent = ns))
            )),
            type = "message"
          )
        )
        NULL
      },
      error = function(e) conditionMessage(e)
    )
    timings[page] <- proc.time()[["elapsed"]] - started
    if (!is.null(err)) {
      failures[page] <- err
    }
  }
  slowest <- utils::head(sort(timings, decreasing = TRUE), 5)
  message(
    sprintf(
      "Examples: %d pages in %.1f s; slowest: ",
      length(timings),
      sum(timings)
    ),
    paste(sprintf("%s %.2f s", names(slowest), slowest), collapse = ", ")
  )
  expect(
    length(failures) == 0,
    paste(sprintf("%s: %s", names(failures), failures), collapse = "\n")
  )
  expect_lt(sum(timings), 60)
})

test_that("every function in R/ has a man page", {
  r_dir <- test_path("..", "..", "R")
  skip_if_not(dir.exists(r_dir), "R/ sources are not available")
  defined <- unlist(lapply(
    list.files(r_dir, "[.]R$", full.names = TRUE),
    function(file) {
      exprs <- parse(file, keep.source = FALSE)
      is_fn <- vapply(
        exprs,
        \(e) {
          is.call(e) &&
            deparse(e[[1]])[1] %in% c("<-", "=") &&
            is.call(e[[3]]) &&
            identical(e[[3]][[1]], as.name("function"))
        },
        TRUE
      )
      vapply(exprs[is_fn], \(e) deparse(e[[2]]), "")
    }
  ))
  aliases <- unlist(lapply(rd_pages(), tools:::.Rd_get_metadata, "alias"))
  missing <- setdiff(defined, c(aliases, undocumented_pending))
  expect(
    length(missing) == 0,
    paste("Functions with no man page:", paste(missing, collapse = ", "))
  )
})
