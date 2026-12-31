# Every function has a man page, and every man page an example that runs
# (decision 0055). Examples sit in \dontrun{} for altdoc, so R CMD check skips
# them; this test runs them all. Guarded examples (live API, network, an
# interactive session) see no key and no data/ here, so their guard is FALSE
# and they cost nothing. Examples on a CFBD fixture are skipped where those
# fixtures are not built.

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

# Rd accessors on the public Rd_tag attribute (instead of tools:::.Rd_get_*).
rd_section <- function(rd, tag) {
  hit <- Filter(\(s) identical(attr(s, "Rd_tag"), paste0("\\", tag)), rd)
  if (!length(hit)) {
    return(NULL)
  }
  section <- hit[[1]]
  class(section) <- "Rd"
  section
}

rd_metadata <- function(rd, tag) {
  hit <- Filter(\(s) identical(attr(s, "Rd_tag"), paste0("\\", tag)), rd)
  vapply(hit, \(s) trimws(paste(unlist(s), collapse = "")), "")
}

rd_layer <- function(rd) {
  paste(rd_metadata(rd, "concept"), collapse = " ")
}

rd_example_code <- function(rd) {
  out <- withr::local_tempfile(fileext = ".R")
  tools::Rd2ex(rd, out, commentDontrun = FALSE, commentDonttest = FALSE)
  if (file.exists(out)) readLines(out, warn = FALSE) else character()
}

# The \usage body as R code: drop the "\usage{" ... "}" wrapper and write S3
# methods as plain calls.
rd_usage_exprs <- function(rd) {
  parts <- as.character(rd_section(rd, "usage"))
  if (!length(parts)) {
    return(expression())
  }
  text <- paste(parts[-c(1, 2, length(parts))], collapse = "")
  text <- gsub("\\\\method\\{([^}]*)\\}\\{([^}]*)\\}", "\\1.\\2", text)
  tryCatch(parse(text = text), error = function(e) expression())
}

# Argument names in a page's \usage (R CMD check skips internal pages).
rd_usage_args <- function(rd) {
  args <- unlist(lapply(rd_usage_exprs(rd), function(e) {
    if (!is.call(e) || identical(e[[1]], as.name("<-"))) {
      return(character())
    }
    a <- as.list(e)[-1]
    nm <- names(a) %||% rep("", length(a))
    ifelse(nzchar(nm), nm, vapply(a, \(x) paste(deparse(x), collapse = ""), ""))
  }))
  unique(args)
}

rd_argument_names <- function(rd) {
  args <- rd_section(rd, "arguments")
  is_item <- vapply(args, \(s) identical(attr(s, "Rd_tag"), "\\item"), TRUE)
  items <- vapply(
    args[is_item],
    \(s) paste(unlist(s[[1]]), collapse = ""),
    ""
  )
  trimws(unlist(strsplit(items, ",")))
}

# Parsed once: the Rd database and each page's example code serve every test
# below (parsing them per test cost about 10 s of the file's time).
db <- rd_pages()
example_code <- lapply(db, rd_example_code)

test_that("every man page has an example", {
  has_example <- lengths(example_code) > 0
  missing <- names(db)[!has_example]
  expect(
    length(missing) == 0,
    paste("Man pages with no example:", paste(missing, collapse = ", "))
  )
})

test_that("every man page is fully documented", {
  problems <- character()
  for (page in names(db)) {
    rd <- db[[page]]
    has <- function(section) length(rd_section(rd, section)) > 0
    if (!nzchar(rd_layer(rd))) {
      problems <- c(problems, paste0(page, ": no @family"))
    }
    if (!has("description")) {
      problems <- c(problems, paste0(page, ": no description"))
    }
    is_function <- any(vapply(rd_usage_exprs(rd), is.call, TRUE))
    if (is_function && !has("value")) {
      problems <- c(problems, paste0(page, ": no @return"))
    }
    wide <- sum(nchar(example_code[[page]]) > 100)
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
  # The card examples read the checkout's cards (card_root()); the working
  # directory below is a temporary one.
  withr::local_envvar(
    CFBD_API_KEY = "",
    CFB2NFL_ROOT = normalizePath(test_path("..", ".."))
  )
  # R CMD check runs the tests from an installed copy with no vignettes/
  # (.Rbuildignore), so the card examples have no cards to read there.
  has_cards <- dir.exists(test_path("..", "..", "vignettes"))
  has_bundle <- all(
    c("outcomes", "dimension_organization") %in% fixture_names()
  )
  # One page's example, run in a worker: its own directory, so pages that
  # write files cannot collide, and interactive() FALSE, because examples
  # guard on it (app_server opens a blocking app). It carries only the
  # page's code, not this test's environment.
  run_example <- function(code) {
    started <- proc.time()[["elapsed"]]
    dir <- tempfile("example-")
    dir.create(dir)
    owd <- setwd(dir)
    on.exit(setwd(owd))
    env <- new.env(parent = asNamespace("cfb2nfl"))
    env$interactive <- function() FALSE
    err <- tryCatch(
      {
        utils::capture.output(
          utils::capture.output(
            suppressWarnings(suppressMessages(
              eval(parse(text = code), envir = env)
            )),
            type = "message"
          )
        )
        NULL
      },
      error = function(e) conditionMessage(e)
    )
    list(err = err, secs = proc.time()[["elapsed"]] - started)
  }
  environment(run_example) <- globalenv()
  pages <- names(db)[lengths(example_code) > 0]
  # Four worker processes (a GitHub runner's cores) run the pages; each loads
  # the package the way this session did. Sockets rather than fork(): macOS
  # cannot fork a process whose font libraries are already initialised. The
  # workers inherit the environment set above. The first worker builds the
  # fixture DuckDB while the others load, and all of them share it: every
  # example opens it read-only. (No example reads the empty one.)
  workers <- min(4L, parallel::detectCores())
  root <- normalizePath(test_path("..", ".."))
  cl <- parallel::makePSOCKcluster(workers)
  on.exit(parallel::stopCluster(cl), add = TRUE)
  setup <- function(i, root, dev, bundle) {
    if (dev) {
      pkgload::load_all(root, quiet = TRUE)
    } else {
      loadNamespace("cfb2nfl")
    }
    if (i == 1L && bundle) asNamespace("cfb2nfl")$fixture_duckdb()
  }
  share <- function(path) {
    assign("duckdb", path, envir = asNamespace("cfb2nfl")$fixture_cache)
    NULL
  }
  environment(setup) <- environment(share) <- globalenv()
  built <- parallel::clusterApply(
    cl,
    seq_len(workers),
    setup,
    root = root,
    dev = dir.exists(file.path(root, "R")),
    bundle = has_bundle
  )
  if (has_bundle) {
    parallel::clusterCall(cl, share, built[[1]])
  }
  pass_started <- proc.time()[["elapsed"]]
  results <- parallel::clusterApplyLB(cl, example_code[pages], run_example)
  pass_secs <- proc.time()[["elapsed"]] - pass_started
  names(results) <- pages
  timings <- vapply(results, \(r) if (is.list(r)) r$secs else NA_real_, 0)
  failures <- c()
  for (page in pages) {
    r <- results[[page]]
    err <- if (is.list(r)) r$err else paste("the worker failed:", r)
    # CFBD fixtures are built per machine; without them (fork CI) their
    # examples have nothing to read.
    no_cards <- !has_cards &&
      grepl("cannot open the connection", err, fixed = TRUE)
    # Fork PRs get no CFBD fixtures, so fixture_duckdb() builds a partial
    # bundle and examples fail on tables that exist only in the full one.
    no_bundle <- !has_bundle &&
      grepl("Catalog Error|No CFBD fixtures", err)
    if (
      !is.null(err) &&
        !grepl("No fixture", err, fixed = TRUE) &&
        !no_cards &&
        !no_bundle
    ) {
      failures[page] <- err
    }
  }
  slowest <- utils::head(sort(timings, decreasing = TRUE), 5)
  message(
    sprintf(
      "Examples: %d pages in %.1f s on %d workers (%.1f s of work); slowest: ",
      length(timings),
      pass_secs,
      workers,
      sum(timings, na.rm = TRUE)
    ),
    paste(sprintf("%s %.2f s", names(slowest), slowest), collapse = ", ")
  )
  expect(
    length(failures) == 0,
    paste(sprintf("%s: %s", names(failures), failures), collapse = "\n")
  )
  # F30 budget: the file passes in under 30 s; this pass is most of it.
  expect_lt(pass_secs, 30)
})

test_that("every function in R/ has a man page", {
  # Under R CMD check the tests run from cfb2nfl.Rcheck/, which keeps the
  # unpacked sources in 00_pkg_src/.
  root <- test_path("..", "..")
  r_dir <- c(
    file.path(root, "R"),
    file.path(root, "00_pkg_src", "cfb2nfl", "R")
  )
  r_dir <- r_dir[dir.exists(r_dir)][1]
  skip_if(is.na(r_dir), "R/ sources are not available")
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
  aliases <- unlist(lapply(db, rd_metadata, "alias"))
  missing <- setdiff(defined, aliases)
  expect(
    length(missing) == 0,
    paste("Functions with no man page:", paste(missing, collapse = ", "))
  )
})
