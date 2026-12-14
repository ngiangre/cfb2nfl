# Scrape NFL draft early-declaration lists into data-raw/declarations/.
#
# Decision 0072 (as amended): committed rows come from Wikipedia's freely
# licensed (CC BY-SA 4.0) "List of <year> NFL draft early entrants" pages
# for 2011-2019; for 2020-2026, where no Wikipedia page exists, the facts
# (name/position/school/status) come from the NFL's own releases or their
# verbatim reprints. The manifest records every source URL used, the
# official release URL for provenance, and retrieval dates.
#
# Run: Rscript data-raw/scrape-declarations.R [year ...]   (default: all)
#
# The script fetches at most one page per source, politely, at build time.
# No CFBD calls; nothing here touches the pipeline.

library(rvest)
library(tibble)
library(dplyr, warn.conflicts = FALSE)
library(stringr)
library(purrr)

out_dir <- file.path("data-raw", "declarations")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

# One entry per fetched document. `parser` picks the extraction routine;
# `official` is the NFL's own release (for provenance even when parsed
# from a reprint); `name_flipped` handles "Last, First" ordering.
sources <- list(
  "2011" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2011_NFL_draft_early_entrants",
    parser = "wiki",
    official = "https://www.nfl.com/news/record-56-players-granted-draft-eligibility-09000d5d81dc8b55"
  )),
  "2012" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2012_NFL_draft_early_entrants",
    parser = "wiki",
    official = "https://www.nfl.com/news/nfl-officially-grants-draft-eligibility-to-65-underclassmen-09000d5d82621943"
  )),
  "2013" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2013_NFL_draft_early_entrants",
    parser = "wiki"
  )),
  "2014" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2014_NFL_draft_early_entrants",
    parser = "wiki"
  )),
  "2015" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2015_NFL_draft_early_entrants",
    parser = "wiki"
  )),
  "2016" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2016_NFL_draft_early_entrants",
    parser = "wiki"
  )),
  "2017" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2017_NFL_draft_early_entrants",
    parser = "wiki"
  )),
  "2018" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2018_NFL_draft_early_entrants",
    parser = "wiki"
  )),
  "2019" = list(list(
    url = "https://en.wikipedia.org/wiki/List_of_2019_NFL_draft_early_entrants",
    parser = "wiki"
  )),
  "2020" = list(list(
    url = "https://www.acmepackingcompany.com/2020/1/22/21076866/2020-nfl-draft-full-list-of-115-players-approved-as-early-entrants",
    parser = "table_release",
    name_flipped = TRUE,
    official = "https://www.nfl.com/news/list-of-underclassmen-granted-eligibility-for-2020-nfl-draft-0ap3000001098109"
  )),
  "2021" = list(list(
    url = "https://draftinsiders.com/DraftInsiders/declared-underclassmen-for-the-nfl-draft-2021/?print=print",
    parser = "line_list",
    official = "https://nflcommunications.com/Pages/98-PLAYERS-GRANTED-SPECIAL-ELIGIBILITY-FOR-2021-NFL-DRAFT.aspx"
  )),
  "2022" = list(list(
    url = "https://steelersdepot.com/2022/01/73-players-granted-special-eligibility-for-2022-nfl-draft/",
    parser = "numbered_text",
    official = "https://nflcommunications.com/Pages/73-Players-Granted-Special-Eligibility-for-2022-NFL-Draft-.aspx"
  )),
  "2023" = list(list(
    url = "https://steelersdepot.com/2023/01/69-players-granted-special-eligibility-for-2023-nfl-draft/",
    parser = "numbered_text"
  )),
  "2024" = list(
    list(
      url = "https://www.nfl.com/news/thirty-four-players-granted-special-eligibility-for-2024-nfl-draft",
      parser = "line_list"
    ),
    list(
      url = "https://www.nfl.com/news/twenty-additional-players-granted-special-eligibility-for-2024-nfl-draft-for-total-of-54-players",
      parser = "line_list"
    )
  ),
  "2025" = list(list(
    url = "https://www.nfl.com/news/fifty-five-players-granted-special-eligibility-for-2025-nfl-draft",
    parser = "line_list",
    official = "https://media.nfl.com/football-information/2024/news/55-players-granted-special-eligibility-for-2025-nfl-draft"
  )),
  "2026" = list(list(
    url = "https://www.nfl.com/news/forty-two-players-granted-special-eligibility-for-2026-nfl-draft",
    parser = "line_list",
    official = "https://media.nfl.com/football-information/2025/news/42-players-granted-special-eligibility-for-2026-nfl-draft"
  ))
)

position_tokens <- "QB|RB|FB|WR|TE|OT|OG|G|C|T|OL|DT|DE|DL|NT|LB|EDGE|CB|S|DB|K|P|LS|RS|LS"

strip_refs <- \(x) {
  x |>
    str_replace_all("\\[[a-z0-9 ]*\\]", "") |> # wiki citation marks
    str_replace_all("[\\u2013\\u2014]", "-") |>
    str_squish()
}

classify_heading <- \(h) {
  hl <- str_to_lower(h)
  case_when(
    str_detect(hl, "without the need|inquir|expire") ~ "other_eligible",
    str_detect(hl, "degree") ~ "degree",
    str_detect(
      hl,
      "special eligibility|early eligibility|granted"
    ) ~ "special_eligibility",
    TRUE ~ NA_character_
  )
}

empty_rows <- \() {
  tibble(
    name = character(),
    position = character(),
    school = character(),
    declaration_type = character(),
    drafted_by = character(),
    draft_pick = integer()
  )
}

# --- Wikipedia pages --------------------------------------------------------
# One legend table ("Year | Interpretation") plus one table per eligibility
# category; the nearest preceding heading gives the category.
wiki_heading_map <- function(pg) {
  els <- pg |> html_elements("h2, h3, h4, table")
  kind <- NA_character_
  out <- list()
  for (e in els) {
    if (xml2::xml_name(e) != "table") {
      kind <- classify_heading(html_text2(e))
      next
    }
    t <- tryCatch(html_table(e), error = \(e) NULL)
    if (is.null(t) || nrow(t) == 0) {
      next
    }
    if (identical(names(t)[1], "Year") && ncol(t) == 2) {
      next # legend / count tables
    }
    out[[length(out) + 1]] <- list(table = t, type = kind)
  }
  out
}

wiki_cols <- \(t) {
  if (!"Name" %in% names(t)) {
    return(tibble(
      name = character(),
      position = character(),
      school = character(),
      declaration_type = character(),
      drafted_by = character(),
      draft_pick = integer()
    ))
  }
  t <- t |> select(where(~ !all(is.na(.x) | .x == "")))
  # unify the two header shapes seen across years
  nm <- names(t)
  draft_col <- intersect(nm, c("Drafted by", "Team"))
  pick_col <- intersect(nm, c("Draft pos.", "Pick"))
  t |>
    transmute(
      name = strip_refs(t[["Name"]]),
      position = str_to_upper(strip_refs(t[["Position"]])),
      school = strip_refs(t[["School"]]),
      declaration_type = attr(t, "decl_type") %||% NA_character_,
      drafted_by = if (length(draft_col)) {
        strip_refs(t[[draft_col]])
      } else {
        NA_character_
      },
      draft_pick = suppressWarnings(as.integer(strip_refs(t[[pick_col]])))
    )
}

parse_wiki <- \(url) {
  pg <- read_html(url)
  parts <- wiki_heading_map(pg)
  parts |>
    keep(\(p) !is.null(p$type)) |>
    map(\(p) {
      t <- p$table
      attr(t, "decl_type") <- p$type
      wiki_cols(t)
    }) |>
    list_rbind()
}

# --- "Name, POS, School" line lists (nfl.com news, Draft Insiders) ----------
line_rows <- \(chunk, type) {
  lines <- chunk |> str_split("\n") |> unlist() |> str_trim()
  lines |>
    keep(\(l) {
      str_detect(
        l,
        regex(
          paste0("^[^,]+, (", position_tokens, ")[a-z]*[,.]? "),
          ignore_case = FALSE
        )
      ) ||
        str_detect(l, regex(paste0("^[^,]+, (", position_tokens, ")\\s*$")))
    }) |>
    (\(ls) {
      map2_dfr(ls, seq_along(ls), \(l, k) {
        parts <- str_split(l, ",\\s+")[[1]]
        if (length(parts) >= 3) {
          pos <- parts[2]
          school <- paste(parts[-c(1, 2)], collapse = ", ")
          nm <- parts[1]
        } else if (
          length(parts) == 2 &&
            str_detect(parts[2], regex(paste0("^(", position_tokens, ")")))
        ) {
          m <- str_match(parts[2], paste0("(", position_tokens, ")\\s*(.*)"))
          nm <- parts[1]
          pos <- m[1, 2]
          school <- m[1, 3]
        } else {
          return(NULL)
        }
        tibble(
          name = strip_refs(nm),
          position = str_to_upper(str_extract(
            pos,
            regex(paste0("(", position_tokens, ")"), ignore_case = TRUE)
          )),
          school = strip_refs(school),
          declaration_type = type,
          drafted_by = NA_character_,
          draft_pick = NA_integer_
        )
      })
    })()
}

# The releases print each group after a boilerplate sentence; the text
# between one sentinel's end and the next sentinel's start is that
# sentinel group's list. Scripts and JSON-LD are stripped first: news
# pages embed a copy of the article body that would double every list.
# Sentinel sentences introduce each eligibility group's list; the text
# between one sentinel's end and the next sentinel's start is that group's
# list. Scripts and JSON-LD are stripped first: news pages embed a copy of
# the article body that would double every list.
sentinel_regex <- paste0(
  "listed below have met the league.s three-year eligibility rule|",
  "granted special eligibility for the 20[0-9]{2}|",
  "fulfilled their degree requirements|",
  "without the need for special eligibility|",
  "inquired about their draft status"
)

sentinel_type <- \(matched) {
  ml <- str_to_lower(matched)
  dplyr::case_when(
    str_detect(ml, "listed below") ~ "special_eligibility",
    str_detect(ml, "degree") ~ "degree",
    str_detect(ml, "without the need|inquir") ~ "other_eligible",
    TRUE ~ "special_eligibility"
  )
}

split_sentinels <- \(txt) {
  m <- gregexpr(regex(sentinel_regex, ignore_case = TRUE), txt)[[1]]
  if (m[1] == -1) {
    return(tibble(text = character(), type = character()))
  }
  kinds <- sentinel_type(regmatches(
    txt,
    gregexpr(regex(sentinel_regex, ignore_case = TRUE), txt)
  )[[1]])
  ends <- as.integer(m) + attr(m, "match.length") - 1L
  starts <- ends + 1L
  stops <- c(ends[-1], nchar(txt))
  tibble(
    text = map2_chr(starts, stops, \(a, b) substr(txt, a, b)),
    type = kinds
  )
}

clean_html <- \(url) {
  pg <- read_html(url)
  xml2::xml_remove(xml2::xml_find_all(pg, "//script | //style"))
  pg
}

parse_line_list <- \(url) {
  txt <- clean_html(url) |> html_text2()
  segs <- split_sentinels(txt)
  segs |>
    group_split(type, .keep = TRUE) |>
    map(\(s) line_rows(s$text, s$type[1])) |>
    list_rbind() |>
    filter(!is.na(name), !is.na(position))
}

# --- Reprints of the release as a numbered "Name Pos College" stream --------
numbered_rows <- \(chunk, type) {
  if (is.na(type)) {
    type <- "unspecified"
  }
  m <- gregexpr(
    paste0(
      "[0-9]{1,3}\\s+(.+?)\\s+(",
      position_tokens,
      ")\\s+(.+?)(?=\\s+[0-9]{1,3}\\s|$)"
    ),
    chunk,
    perl = TRUE
  )[[1]]
  if (m[1] == -1) {
    return(empty_rows())
  }
  starts <- as.integer(m)
  lens <- attr(m, "match.length")
  map2_dfr(seq_along(m), starts, \(k, st) {
    piece <- substr(chunk, st, st + lens[k] - 1)
    p <- str_match(
      piece,
      paste0("^([0-9]{1,3})\\s+(.+?)\\s+(", position_tokens, ")\\s+(.+)$")
    )
    if (is.na(p[1, 1])) {
      return(NULL)
    }
    tibble(
      # p[1, 1] is the full match; the capture groups start at p[1, 2].
      name = strip_refs(p[1, 3]),
      position = p[1, 4],
      school = strip_refs(p[1, 5]),
      declaration_type = type,
      drafted_by = NA_character_,
      draft_pick = NA_integer_
    )
  })
}

parse_numbered_text <- \(url) {
  txt <- clean_html(url) |> html_text2()
  segs <- split_sentinels(txt)
  map2_dfr(segs$text, segs$type, numbered_rows)
}

# --- Plain html tables (SB Nation 2020; media.nfl.com 2025/2026 shape) ------
parse_table_release <- \(url, name_flipped = FALSE) {
  pg <- read_html(url)
  tabs <- pg |> html_table()
  txt <- pg |> html_text2()
  tabs |>
    keep(\(t) {
      ncol(t) >= 3 && any(str_detect(str_to_lower(names(t)), "name"))
    }) |>
    map(\(t) {
      nm <- str_to_lower(names(t))
      type_col <- which(nm == "status")
      types <- if (length(type_col)) {
        t[[type_col]] |>
          str_to_lower() |>
          (\(s) {
            case_when(
              str_detect(s, "special") ~ "special_eligibility",
              str_detect(s, "degree") ~ "degree",
              is.na(s) ~ NA_character_,
              TRUE ~ "other_eligible"
            )
          })()
      } else {
        classify_heading(txt)
      }
      flip <- \(x) {
        if (name_flipped) {
          str_split(x, ",\\s*") |>
            map(\(p) paste(rev(p), collapse = " ")) |>
            unlist()
        } else {
          x
        }
      }
      transmute(
        t,
        name = strip_refs(flip(t[["Name"]])),
        position = str_to_upper(strip_refs(t[["Position"]])),
        school = strip_refs((t[["College"]] %||% t[["School"]])),
        declaration_type = types,
        drafted_by = NA_character_,
        draft_pick = NA_integer_
      )
    }) |>
    list_rbind()
}

# --- Run --------------------------------------------------------------------
fetch_one <- \(year, src) {
  cat("fetching", year, src$parser, src$url, "\n")
  Sys.sleep(2)
  rows <- switch(
    src$parser,
    wiki = parse_wiki(src$url),
    line_list = parse_line_list(src$url),
    numbered_text = parse_numbered_text(src$url),
    table_release = do.call(
      parse_table_release,
      c(list(url = src$url), src["name_flipped"])
    ),
    stop("unknown parser")
  )
  rows |>
    mutate(
      declaration_type = coalesce(declaration_type, "unspecified"),
      draft_year = as.integer(.env$year),
      source_url = src$url,
      source_kind = src$parser,
      official_url = src$official %||% src$url,
      retrieved = as.character(Sys.Date())
    )
}

# Special-eligibility and degree counts as published by the league's own
# releases (2011-2020 from the year table the league's releases carry;
# 2021-2026 from each release's headline numbers). Hand-recorded source
# facts for the consistency check; parsed counts are compared against them.
official_counts <- tibble::tribble(
  ~draft_year , ~official_n_special , ~official_n_degree ,
  2011L       ,  56L                , NA_integer_        ,
  2012L       ,  65L                , NA_integer_        ,
  2013L       ,  73L                , NA_integer_        ,
  2014L       ,  98L                , NA_integer_        ,
  2015L       ,  74L                , NA_integer_        ,
  2016L       ,  96L                , NA_integer_        ,
  2017L       ,  95L                , NA_integer_        ,
  2018L       , 106L                , 14L                ,
  2019L       , 103L                , NA_integer_        ,
  2020L       ,  99L                , 16L                ,
  2021L       ,  98L                , 30L                ,
  2022L       ,  73L                , 27L                ,
  2023L       ,  69L                , 13L                ,
  2024L       ,  54L                ,  4L                ,
  2025L       ,  55L                , 15L                ,
  2026L       ,  42L                , 21L
)

args <- commandArgs(TRUE)
manifest_only <- "--manifest-only" %in% args
years <- setdiff(args, "--manifest-only")
if (!length(years)) {
  years <- names(sources)
}

if (manifest_only) {
  all_rows <- list.files(out_dir, "^[0-9]{4}\\.csv$", full.names = TRUE) |>
    purrr::map(\(f) utils::read.csv(f, colClasses = "character")) |>
    purrr::list_rbind() |>
    dplyr::mutate(draft_year = as.integer(draft_year))
} else {
  all_rows <- map_dfr(unlist(years), \(y) {
    sources[[y]] |> map(\(s) fetch_one(y, s)) |> list_rbind()
  }) |>
    # A draft year can span several releases that republish earlier names
    # (2024's two announcements): one row per person and category.
    dplyr::distinct(
      .data$draft_year,
      .data$name,
      .data$school,
      .data$declaration_type,
      .keep_all = TRUE
    )
}

write_csv <- \(d, p) utils::write.csv(d, p, row.names = FALSE, na = "")

all_rows |>
  group_split(draft_year) |>
  walk(\(d) {
    y <- d$draft_year[1]
    write_csv(d, file.path(out_dir, paste0(y, ".csv")))
    cat(
      y,
      ":",
      nrow(d),
      "rows:",
      paste(
        names(table(d$declaration_type)),
        table(d$declaration_type),
        collapse = "; "
      ),
      "\n"
    )
  })

manifest <- all_rows |>
  group_by(draft_year) |>
  summarise(
    source_url = paste(unique(source_url), collapse = "; "),
    official_url = paste(unique(official_url), collapse = "; "),
    source_kind = paste(unique(source_kind), collapse = "; "),
    n_total = n(),
    n_special = sum(declaration_type == "special_eligibility", na.rm = TRUE),
    n_degree = sum(declaration_type == "degree", na.rm = TRUE),
    n_other = sum(declaration_type == "other_eligible", na.rm = TRUE),
    n_unspecified = sum(declaration_type == "unspecified", na.rm = TRUE),
    retrieved = max(retrieved),
    .groups = "drop"
  ) |>
  dplyr::left_join(official_counts, by = "draft_year")
write_csv(manifest, file.path(out_dir, "manifest.csv"))
print(manifest)
