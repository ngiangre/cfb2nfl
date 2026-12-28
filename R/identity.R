# F26 slice 1: one identifier per row, and the people they resolve to.

# Concept codes for the identifier namespaces (design doc section 3), in
# person_key precedence order.
identifier_namespaces <- c(
  athlete = "college_football_data_athlete",
  gsis = "national_football_league_game_stats_and_info_service",
  pfr = "pro_football_reference",
  sports_reference = "sports_reference_college_football",
  nfl_athlete = "college_football_data_national_football_league_athlete",
  recruit = "college_football_data_recruit",
  coach = "college_football_data_coach"
)

# Link methods in priority order: the strongest method on a node's edges wins.
identifier_methods <- c(
  "transfer_link",
  "draft_slot",
  "name_guard",
  "name_and_school",
  "undrafted_name_match",
  "same_source_row",
  "native",
  "unlinked"
)

# Id columns per published table. Lazy tables are read with distinct_values().
#' Id columns of each published table, by namespace
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   identifier_columns()$picks
#' }
#' @return A named list, one element per published table, each a named character
#'   vector of namespaces keyed by id column.
identifier_columns <- function() {
  ns <- as.list(identifier_namespaces)
  list(
    roster = c(playerId = ns$athlete),
    player_stats = c(playerId = ns$athlete),
    game_player_stats = c(playerId = ns$athlete),
    play_stats = c(athleteId = ns$athlete),
    picks = c(
      collegeAthleteId = ns$athlete,
      nflAthleteId = ns$nfl_athlete
    ),
    nfl_draft_picks = c(
      gsis_id = ns$gsis,
      pfr_player_id = ns$pfr,
      cfb_player_id = ns$sports_reference
    ),
    combine = c(
      athlete_id = ns$athlete,
      pfr_id = ns$pfr,
      cfb_id = ns$sports_reference
    ),
    recruiting = c(playerId = ns$recruit),
    coaches = c(coach_id = ns$coach),
    nfl_rosters = c(gsis_id = ns$gsis),
    nfl_rosters_weekly = c(gsis_id = ns$gsis, pfr_id = ns$pfr),
    nfl_player_stats = c(gsis_id = ns$gsis),
    nfl_snap_counts = c(pfr_player_id = ns$pfr),
    # The statistic tables carry their own identifier_namespace column, so
    # identifier_nodes() labels their rows per row; the values here are only
    # the fallback that keys them into the table list (decision 0067).
    statistic_player_play = c(identifier_value = ns$athlete),
    statistic_player_game = c(identifier_value = ns$athlete),
    statistic_player_season = c(identifier_value = ns$athlete),
    statistic_player_career = c(identifier_value = ns$gsis),
    outcomes = c(playerId = ns$athlete, gsis_id = ns$gsis)
  )
}

# Ids as text. Doubles print without scientific notation; NA stays NA.
#' Render ids as text
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   id_text(c(101L, NA))
#' }
#' @param x Ids as text, integer or double.
#' @return Character vector, `NA` where `x` is `NA`.
id_text <- function(x) {
  out <- if (is.double(x)) {
    format(x, scientific = FALSE, trim = TRUE, digits = 15)
  } else {
    as.character(x)
  }
  out[is.na(x)] <- NA_character_
  out
}

# Every distinct id value in each supplied table, under its namespace.
#' Every distinct id value in the supplied tables
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   identifier_nodes(list(picks = load_fixture("picks")))
#' }
#' @param tables Named list of cleaned published tables.
#' @return Tibble: `namespace`, `identifier_value`, `first_source_table`.
identifier_nodes <- function(tables) {
  map <- identifier_columns()
  out <- list()
  for (tbl in intersect(names(tables), names(map))) {
    for (col in names(map[[tbl]])) {
      # A table that carries its own identifier_namespace column (the
      # statistic tables, decision 0067) labels each row itself; the map's
      # namespace is the fallback for tables with a single-namespace column.
      if (
        "identifier_namespace" %in%
          names(collect_cols(tables[[tbl]], "identifier_namespace"))
      ) {
        pairs <- collect_cols(
          tables[[tbl]],
          c("identifier_namespace", col)
        )
        vals <- id_text(pairs[[col]])
        keep <- !is.na(vals) & nzchar(vals)
        out[[length(out) + 1L]] <- tibble::tibble(
          namespace = pairs$identifier_namespace[keep],
          identifier_value = vals[keep],
          first_source_table = tbl
        )
      } else {
        vals <- id_text(distinct_values(tables[[tbl]], col))
        vals <- vals[!is.na(vals) & nzchar(vals)]
        out[[length(out) + 1L]] <- tibble::tibble(
          namespace = map[[tbl]][[col]],
          identifier_value = vals,
          first_source_table = tbl
        )
      }
    }
  }
  dplyr::bind_rows(out) |>
    dplyr::distinct(.data$namespace, .data$identifier_value, .keep_all = TRUE)
}

# One edge per pair of ids; pairs with a missing side add nothing.
#' Edges between two id columns of one source
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   pair_edges("a", c("1", NA), "b", c("2", "3"), "native", "native", NA, "k", "t")
#' }
#' @param a_ns,b_ns Namespaces of the two sides.
#' @param a,b Id vectors on the two sides.
#' @param la,lb Link methods for the two sides (scalar or per row).
#' @param fn Function that made the link (scalar or per row).
#' @param kind Edge kind, for the conflict rule.
#' @param table Source table name.
#' @return Tibble of edges (`a_key`, `b_key`, `la`, `lb`, `fn`, `kind`, `table`), one per pair with both ids present.
pair_edges <- function(a_ns, a, b_ns, b, la, lb, fn, kind, table) {
  a <- id_text(a)
  b <- id_text(b)
  keep <- !is.na(a) & !is.na(b) & nzchar(a) & nzchar(b)
  n <- length(a)
  tibble::tibble(
    a_key = paste(a_ns, a)[keep],
    b_key = paste(b_ns, b)[keep],
    a_ns = a_ns,
    b_ns = b_ns,
    la = rep_len(la, n)[keep],
    lb = rep_len(lb, n)[keep],
    fn = rep_len(fn, n)[keep],
    kind = kind,
    table = table
  )
}

#' Edges from the existing linkers and the same-row pairs
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   identifier_edges(list(picks = load_fixture("picks")))
#' }
#' @param tables Named list of cleaned published tables.
#' @param transfer_links Optional transfer links table.
#' @return Tibble of all edges, with one row per linked pair.
identifier_edges <- function(tables, transfer_links = NULL) {
  ns <- as.list(identifier_namespaces)
  picks <- tables$picks
  ndp <- tables$nfl_draft_picks
  combine <- tables$combine
  roster <- tables$roster
  recruiting <- tables$recruiting
  outcomes <- tables$outcomes

  out <- list()
  if (!is.null(picks)) {
    out$picks_row <- pair_edges(
      ns$athlete,
      picks$collegeAthleteId,
      ns$nfl_athlete,
      picks$nflAthleteId,
      "native",
      "same_source_row",
      NA_character_,
      "same_row",
      "picks"
    )
  }
  if (!is.null(ndp)) {
    out$nfl_row <- dplyr::bind_rows(
      pair_edges(
        ns$gsis,
        ndp$gsis_id,
        ns$pfr,
        ndp$pfr_player_id,
        "same_source_row",
        "same_source_row",
        NA_character_,
        "same_row",
        "nfl_draft_picks"
      ),
      pair_edges(
        ns$gsis,
        ndp$gsis_id,
        ns$sports_reference,
        ndp$cfb_player_id,
        "same_source_row",
        "same_source_row",
        NA_character_,
        "same_row",
        "nfl_draft_picks"
      )
    )
  }
  if (!is.null(picks) && !is.null(ndp)) {
    # Only the name-guarded slot match (link_nfl_draft) carries a link.
    linked <- link_nfl_draft(picks, ndp) |>
      dplyr::filter(!is.na(.data$gsis_id))
    out$draft_slot <- dplyr::bind_rows(
      pair_edges(
        ns$athlete,
        linked$collegeAthleteId,
        ns$gsis,
        linked$gsis_id,
        "native",
        "draft_slot",
        "link_nfl_draft",
        "draft",
        "picks"
      ),
      pair_edges(
        ns$athlete,
        linked$collegeAthleteId,
        ns$pfr,
        linked$pfr_player_id,
        "native",
        "draft_slot",
        "link_nfl_draft",
        "draft",
        "picks"
      )
    )
  }
  if (!is.null(combine) && "athlete_id" %in% names(combine)) {
    method <- c(
      draft_slot = "draft_slot",
      name_school = "name_and_school",
      unmatched = "unlinked"
    )[combine$link_method]
    out$combine <- dplyr::bind_rows(
      pair_edges(
        ns$athlete,
        combine$athlete_id,
        ns$pfr,
        combine$pfr_id,
        "native",
        method,
        "link_combine",
        "combine",
        "combine"
      ),
      pair_edges(
        ns$athlete,
        combine$athlete_id,
        ns$sports_reference,
        combine$cfb_id,
        "native",
        method,
        "link_combine",
        "combine",
        "combine"
      )
    )
  }
  if (!is.null(roster) && !is.null(recruiting)) {
    player_season <- roster |>
      dplyr::distinct(.data$playerId, .data$first_name, .data$last_name) |>
      dplyr::mutate(player = paste(.data$first_name, .data$last_name))
    matched <- link_recruiting(player_season, recruiting) |>
      dplyr::filter(.data$recruit_matched)
    out$recruiting <- pair_edges(
      ns$recruit,
      matched$playerId,
      ns$athlete,
      matched$playerId,
      "name_guard",
      "native",
      "link_recruiting",
      "recruiting",
      "recruiting"
    )
  }
  if (!is.null(transfer_links)) {
    out$transfer <- pair_edges(
      ns$athlete,
      transfer_links$playerId,
      ns$athlete,
      transfer_links$linked_id,
      "transfer_link",
      "native",
      "link_transfer_ids",
      "transfer",
      "transfer_links"
    )
  }
  if (!is.null(outcomes) && "gsis_id" %in% names(outcomes)) {
    # Toy inputs may carry no draft label; those gsis links are name matches.
    if ("outcome_drafted_next_draft" %in% names(outcomes)) {
      outcomes$drafted <- outcomes$outcome_drafted_next_draft %in% TRUE
    } else {
      outcomes$drafted <- FALSE
    }
    pairs <- dplyr::distinct(
      outcomes,
      .data$playerId,
      .data$gsis_id,
      .data$drafted
    )
    # A drafted player's gsis comes from the draft-slot-resolved pick lookup
    # (name-guarded in link_nfl_draft and by the outcome builder's own id +
    # name + team guards), so it carries the draft-slot label; only an
    # undrafted player's gsis rests on the name match alone.
    method <- dplyr::if_else(
      pairs$drafted,
      "draft_slot",
      "undrafted_name_match"
    )
    out$outcomes <- pair_edges(
      ns$athlete,
      pairs$playerId,
      ns$gsis,
      pairs$gsis_id,
      method,
      method,
      "resolve_nfl_outcome",
      "outcome",
      "outcomes"
    )
  }
  template <- tibble::tibble(
    a_key = character(),
    b_key = character(),
    a_ns = character(),
    b_ns = character(),
    la = character(),
    lb = character(),
    fn = character(),
    kind = character(),
    table = character()
  )
  dplyr::bind_rows(c(list(template), out))
}

# Union-find over node indices 1..n: a root for every node.
#' Connected-component roots by union-find
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   identifier_roots(3L, 1L, 2L)
#' }
#' @param n Number of nodes.
#' @param i,j Integer node indices joined by each edge.
#' @return Integer vector of length `n`: each node's component root.
identifier_roots <- function(n, i, j) {
  # Vectorised hooking: each pass hooks every component root onto the lowest
  # root it shares an edge with, then flattens the forest, so a root ends as
  # the lowest node index of its component (as the one-edge-at-a-time loop
  # gave) in a handful of passes rather than one R call per edge.
  parent <- seq_len(n)
  repeat {
    pi <- parent[i]
    pj <- parent[j]
    apart <- pi != pj
    if (!any(apart)) {
      break
    }
    high <- pmax(pi[apart], pj[apart])
    low <- pmin(pi[apart], pj[apart])
    pick <- order(high, low, method = "radix")
    pick <- pick[!duplicated(high[pick])]
    parent[high[pick]] <- low[pick]
    repeat {
      up <- parent[parent]
      if (identical(up, parent)) {
        break
      }
      parent <- up
    }
  }
  parent
}

#' Resolve every published identifier to the person it identifies
#'
#' One row per `(namespace, identifier_value)` across the supplied tables. Ids
#' are nodes and links are edges (design doc section 6): an id that a `link_*()`
#' function nulled adds no edge. Each connected component is one person,
#' named by its anchor id (CFBD athlete first, then the namespace order in
#' `identifier_namespaces`, lowest value first).
#'
#' A gsis id matched by name to several CFBD ids that `transfer_links` does not
#' join gets no edges; the gsis id and each of those CFBD ids are flagged
#' `conflicting_link` and keep their own people. Recycled CFBD ids are flagged
#' `reused_identifier` and still merge (decision 0022). An outcome edge's
#' label records how its gsis was resolved: `draft_slot` for a drafted
#' player's pick lookup, `undrafted_name_match` for the name guard alone.
#' `strong_bridge` marks a person whose athlete ids stay connected without
#' any name-only edge (decision 0073).
#'
#' @param tables Named list of cleaned published tables (names as in the
#'   pipeline). Tables not supplied are skipped, so a caller can pass only the
#'   tables it needs.
#' @param transfer_links Optional `transfer_links` table (`playerId`,
#'   `linked_id`), from [link_transfer_ids()].
#'
#' @return A tibble: `person_key`, `namespace`, `identifier_value`,
#'   `link_method`, `link_function`, `reused_identifier`, `conflicting_link`,
#'   `first_source_table`, `strong_bridge`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   out <- build_dimension_identifier(list(picks = load_fixture("picks")))
#'   out
#' }
build_dimension_identifier <- function(tables, transfer_links = NULL) {
  athlete_ns <- identifier_namespaces[["athlete"]]
  nodes <- identifier_nodes(tables)
  edges <- identifier_edges(tables, transfer_links)

  endpoints <- dplyr::bind_rows(
    tibble::tibble(
      namespace = edges$a_ns,
      identifier_value = sub("^[^ ]* ", "", edges$a_key),
      first_source_table = edges$table
    ),
    tibble::tibble(
      namespace = edges$b_ns,
      identifier_value = sub("^[^ ]* ", "", edges$b_key),
      first_source_table = edges$table
    )
  )
  nodes <- dplyr::bind_rows(nodes, endpoints) |>
    dplyr::distinct(.data$namespace, .data$identifier_value, .keep_all = TRUE)
  nodes$key <- paste(nodes$namespace, nodes$identifier_value)
  n <- nrow(nodes)
  # Each edge's end indices, matched once: match() re-hashes every node key.
  a_index <- match(edges$a_key, nodes$key)
  b_index <- match(edges$b_key, nodes$key)

  # Conflicts: a gsis id matched by name to CFBD ids that transfer_links does
  # not join. Such edges are claimed but not added.
  transfer <- edges$kind == "transfer"
  troot <- identifier_roots(n, a_index[transfer], b_index[transfer])
  # A gsis id that claims more than one transfer-root is conflicted.
  claimed <- edges$kind == "outcome"
  claim <- unique(data.frame(
    gsis = edges$b_key[claimed],
    root = troot[a_index[claimed]]
  ))
  conflicted_gsis <- unique(claim$gsis[duplicated(claim$gsis)])
  conflicted_edge <- edges$kind == "outcome" & edges$b_key %in% conflicted_gsis
  edges$added <- !conflicted_edge
  conflict_keys <- unique(c(
    edges$b_key[conflicted_edge],
    edges$a_key[conflicted_edge]
  ))
  nodes$conflicting_link <- nodes$key %in% conflict_keys

  added <- edges[edges$added, ]
  root <- identifier_roots(n, a_index[edges$added], b_index[edges$added])
  nodes$root <- root

  # Strong bridge (decision 0073): a person whose athlete ids stay connected
  # once the name-only outcome edges are dropped is one person by
  # source-row evidence (draft slot, combine, same-source rows) even without
  # a transfer fold. The undrafted name match is the one edge a namesake
  # could produce, so it never counts as a bridge.
  is_strong <- edges$added &
    !(edges$kind == "outcome" & edges$la == "undrafted_name_match")
  nodes$strong_root <- identifier_roots(
    n,
    a_index[is_strong],
    b_index[is_strong]
  )

  # Link method per node: the strongest label on its edges. A conflicting
  # node keeps the labels it claimed.
  labels <- dplyr::bind_rows(
    tibble::tibble(
      key = edges$a_key,
      method = edges$la,
      fn = edges$fn,
      added = edges$added
    ),
    tibble::tibble(
      key = edges$b_key,
      method = edges$lb,
      fn = edges$fn,
      added = edges$added
    )
  ) |>
    dplyr::filter(.data$added | .data$key %in% conflict_keys) |>
    dplyr::mutate(priority = match(.data$method, identifier_methods)) |>
    dplyr::arrange(.data$priority) |>
    dplyr::distinct(.data$key, .keep_all = TRUE)
  nodes <- nodes |>
    dplyr::left_join(
      dplyr::select(
        labels,
        key = "key",
        link_method = "method",
        link_function = "fn"
      ),
      by = "key"
    )

  # A component with no CFBD person was never linked to one.
  cfbd_roots <- unique(nodes$root[
    nodes$namespace %in%
      identifier_namespaces[c("athlete", "recruit", "coach")]
  ])
  primary <- nodes$namespace %in%
    identifier_namespaces[c("athlete", "recruit", "coach")]
  nodes$link_method <- dplyr::case_when(
    !nodes$root %in% cfbd_roots ~ "unlinked",
    !is.na(nodes$link_method) ~ nodes$link_method,
    primary ~ "native",
    .default = "unlinked"
  )
  nodes$link_function <- dplyr::if_else(
    nodes$link_method %in% c("native", "same_source_row", "unlinked"),
    NA_character_,
    nodes$link_function
  )

  # Anchor per person: namespace precedence, then the lowest value.
  rank <- match(nodes$namespace, identifier_namespaces)
  num <- suppressWarnings(as.numeric(nodes$identifier_value))
  anchor <- nodes |>
    dplyr::mutate(.rank = rank, .num = num) |>
    dplyr::arrange(.data$.rank, .data$.num, .data$identifier_value) |>
    dplyr::distinct(.data$root, .keep_all = TRUE) |>
    dplyr::select("root", anchor_key = "key")
  nodes <- nodes |>
    dplyr::left_join(anchor, by = "root") |>
    dplyr::mutate(
      person_key = paste0(
        sub(" .*$", "", .data$anchor_key),
        ":",
        sub("^[^ ]* ", "", .data$anchor_key)
      ),
      reused_identifier = .data$namespace ==
        identifier_namespaces[["athlete"]] &
        .data$identifier_value %in%
          reused_ids(tables$roster, picks = tables$picks)
    ) |>
    dplyr::mutate(
      strong_bridge = strong_bridge_flag(
        .data$person_key,
        .data$namespace == athlete_ns,
        .data$strong_root
      )
    )

  nodes |>
    dplyr::select(
      "person_key",
      "namespace",
      "identifier_value",
      "link_method",
      "link_function",
      "reused_identifier",
      "conflicting_link",
      "first_source_table",
      "strong_bridge"
    ) |>
    dplyr::arrange(.data$person_key, .data$namespace, .data$identifier_value)
}

#' Flag a person's athlete ids that hang together on strong edges alone
#'
#' One strong component root among more than one athlete id, flagged on the
#' athlete rows (decision 0073).
#'
#' @param person Person key per node.
#' @param is_athlete Logical, the node is a CFBD athlete id.
#' @param strong_root Strong component root per node.
#' @return Logical vector, one per node.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' strong_bridge_flag(c("p", "p"), c(TRUE, TRUE), c(1L, 1L))
#' }
strong_bridge_flag <- function(person, is_athlete, strong_root) {
  who <- match(person, unique(person))
  athletes <- tabulate(who[is_athlete], max(who, 0L))
  seen <- unique(data.frame(
    who = who[is_athlete],
    root = strong_root[is_athlete]
  ))
  roots <- tabulate(seen$who, max(who, 0L))
  is_athlete & athletes[who] > 1L & roots[who] == 1L
}

# Name of a person from each published source, in the order the person's
# name is taken: roster, picks, nflverse, recruiting, combine, coaches.
#' Names of each identifier, by source table
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   identifier_name_sources(list(picks = load_fixture("picks")))
#' }
#' @param tables Named list of cleaned published tables.
#' @return Tibble: `namespace`, `identifier_value`, `full_name`, `name_source`,
#'   `source_order` (one row per identifier per source that names it).
identifier_name_sources <- function(tables) {
  ns <- as.list(identifier_namespaces)
  join_name <- function(first, last) {
    full <- trimws(paste(
      tidyr::replace_na(first, ""),
      tidyr::replace_na(last, "")
    ))
    dplyr::na_if(full, "")
  }
  specs <- list(
    list(
      table = "roster",
      namespace = ns$athlete,
      id = "playerId",
      name = \(x) join_name(x$first_name, x$last_name),
      source = "roster"
    ),
    list(
      table = "picks",
      namespace = ns$athlete,
      id = "collegeAthleteId",
      name = \(x) x$name,
      source = "picks"
    ),
    list(
      table = "picks",
      namespace = ns$nfl_athlete,
      id = "nflAthleteId",
      name = \(x) x$name,
      source = "picks"
    ),
    list(
      table = "nfl_draft_picks",
      namespace = ns$gsis,
      id = "gsis_id",
      name = \(x) x$pfr_player_name,
      source = "nflverse"
    ),
    list(
      table = "nfl_draft_picks",
      namespace = ns$pfr,
      id = "pfr_player_id",
      name = \(x) x$pfr_player_name,
      source = "nflverse"
    ),
    list(
      table = "nfl_draft_picks",
      namespace = ns$sports_reference,
      id = "cfb_player_id",
      name = \(x) x$pfr_player_name,
      source = "nflverse"
    ),
    list(
      table = "nfl_rosters",
      namespace = ns$gsis,
      id = "gsis_id",
      name = \(x) x$player_name,
      source = "nflverse"
    ),
    list(
      table = "nfl_rosters_weekly",
      namespace = ns$gsis,
      id = "gsis_id",
      name = \(x) x$full_name,
      source = "nflverse"
    ),
    list(
      table = "nfl_rosters_weekly",
      namespace = ns$pfr,
      id = "pfr_id",
      name = \(x) x$full_name,
      source = "nflverse"
    ),
    list(
      table = "nfl_snap_counts",
      namespace = ns$pfr,
      id = "pfr_player_id",
      name = \(x) x$player,
      source = "nflverse"
    ),
    list(
      table = "nfl_player_stats",
      namespace = ns$gsis,
      id = "gsis_id",
      name = \(x) x$player_name,
      source = "nflverse"
    ),
    list(
      table = "recruiting",
      namespace = ns$recruit,
      id = "playerId",
      name = \(x) x$recruit_name,
      source = "recruiting"
    ),
    list(
      table = "combine",
      namespace = ns$athlete,
      id = "athlete_id",
      name = \(x) x$player_name,
      source = "combine"
    ),
    list(
      table = "combine",
      namespace = ns$pfr,
      id = "pfr_id",
      name = \(x) x$player_name,
      source = "combine"
    ),
    list(
      table = "combine",
      namespace = ns$sports_reference,
      id = "cfb_id",
      name = \(x) x$player_name,
      source = "combine"
    ),
    list(
      table = "coaches",
      namespace = ns$coach,
      id = "coach_id",
      name = \(x) x$coach_name,
      source = "coaches"
    )
  )
  out <- list()
  for (i in seq_along(specs)) {
    spec <- specs[[i]]
    x <- tables[[spec$table]]
    if (is.null(x) || !spec$id %in% names(x)) {
      next
    }
    out[[length(out) + 1L]] <- tibble::tibble(
      namespace = spec$namespace,
      identifier_value = id_text(x[[spec$id]]),
      full_name = spec$name(x),
      name_source = spec$source,
      source_order = i
    ) |>
      dplyr::filter(!is.na(.data$identifier_value), !is.na(.data$full_name)) |>
      dplyr::distinct(.data$namespace, .data$identifier_value, .keep_all = TRUE)
  }
  dplyr::bind_rows(out)
}

#' One row per person, from the resolved identifiers
#'
#' One row per component of [build_dimension_identifier()]. The name is taken
#' from the first source, in the order roster, picks, nflverse, recruiting,
#' combine, coaches, that names any of the person's ids; within a source the
#' ids are taken in namespace precedence, then lowest value. `identifier_count`
#' counts the person's ids, and `merged_reused_identifier` is TRUE when one of
#' them is a recycled CFBD id (decision 0022). Height, weight and hometown are
#' left out: they belong to membership and assessment facts (design doc
#' section 6).
#'
#' @param identifier Output of [build_dimension_identifier()].
#' @param tables The same named list of cleaned tables the identifier was built
#'   from, for the names.
#'
#' @return A tibble: `person_key`, `full_name`, `name_source`,
#'   `identifier_count`, `merged_reused_identifier`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   tables <- list(picks = load_fixture("picks"))
#'   build_dimension_person(build_dimension_identifier(tables), tables)
#' }
build_dimension_person <- function(identifier, tables) {
  name_src <- identifier_name_sources(tables)
  named <- identifier |>
    dplyr::select("person_key", "namespace", "identifier_value") |>
    dplyr::inner_join(
      name_src,
      by = c("namespace", "identifier_value"),
      relationship = "many-to-many"
    ) |>
    dplyr::mutate(.rank = match(.data$namespace, identifier_namespaces)) |>
    dplyr::arrange(
      .data$source_order,
      .data$.rank,
      .data$identifier_value
    ) |>
    dplyr::distinct(.data$person_key, .keep_all = TRUE) |>
    dplyr::select("person_key", "full_name", "name_source")
  identifier |>
    dplyr::summarise(
      identifier_count = dplyr::n(),
      merged_reused_identifier = any(.data$reused_identifier %in% TRUE),
      .by = "person_key"
    ) |>
    dplyr::left_join(named, by = "person_key") |>
    dplyr::select(
      "person_key",
      "full_name",
      "name_source",
      "identifier_count",
      "merged_reused_identifier"
    ) |>
    dplyr::arrange(.data$person_key)
}

#' One row per draft pick, with its selectee resolved to a person
#'
#' The draft-selection fact (design doc section 6): every CFBD pick slot with
#' its selectee resolved through [build_dimension_identifier()] and the CFBD
#' and nflverse sources compared. `sources_agree` is `TRUE` when the nflverse
#' slot exists and the two names agree under the [name_agrees()] guard
#' ([normalize_name()] or a benign [name_variant()], issue #243),
#' `FALSE` on a guard failure (the slot occupant is not the CFBD pick's
#' player), and `NA` when the pick has no nflverse slot (outside the 2010+
#' nflverse window). On a guard failure the nflverse person stays a separate
#' row and is recorded in `nflverse_selectee_person_key`; on agreement that
#' person is the selectee, so the column stays `NA`.
#'
#' `selectee_person_key` follows the design's fallback chain — CFBD athlete,
#' then gsis, CFBD NFL athlete, PFR, Sports Reference — but the slot's ids
#' count only when the name guard passed, because on a failure they identify
#' a different person. Picks with no id at all (1988/1996 CFBD gap and other
#' pre-2004 slots) keep `NA`.
#'
#' @param picks Cleaned CFBD picks from [clean_source()].
#' @param nfl_draft_picks Cleaned nflverse draft picks from
#'   [clean_source()].
#' @param identifier Output of [build_dimension_identifier()] over the same
#'   tables.
#'
#' @return A tibble, one row per pick: `draft_year`, `round`, `pick_in_round`,
#'   `overall_pick`, `selectee_person_key`, `nflverse_selectee_person_key`,
#'   `sources_agree`, `national_football_league_club`, `college_team`,
#'   `position`, `side_of_ball` and `age_at_draft`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#'   tables <- list(
#'     picks = load_fixture("picks"),
#'     nfl_draft_picks = load_fixture("nfl_draft_picks")
#'   )
#'   identifier <- build_dimension_identifier(tables)
#'   build_fact_draft_selection(tables$picks, tables$nfl_draft_picks, identifier)
#' }
build_fact_draft_selection <- function(picks, nfl_draft_picks, identifier) {
  ns <- as.list(identifier_namespaces)
  person_of <- identifier |>
    dplyr::select("namespace", "identifier_value", "person_key") |>
    dplyr::distinct()
  resolve <- function(ns, value) {
    tibble::tibble(
      namespace = ns,
      identifier_value = id_text(value)
    ) |>
      dplyr::left_join(person_of, by = c("namespace", "identifier_value")) |>
      dplyr::pull("person_key")
  }
  # The nflverse `pick` column is the overall pick number (decision 0014);
  # the slot join is therefore on overall, while the fact's key keeps CFBD's
  # round and pick-within-round.
  slots <- nfl_draft_picks |>
    dplyr::transmute(
      draft_year = .data$season,
      overall_pick = .data$pick,
      nfl_gsis = .data$gsis_id,
      nfl_pfr = .data$pfr_player_id,
      nfl_cfb = .data$cfb_player_id,
      .nfl_name = .data$pfr_player_name,
      nfl_position = .data$position,
      .side = .data$side,
      nfl_college = .data$college,
      .age = .data$age
    )
  fact <- picks |>
    dplyr::transmute(
      draft_year = .data$year,
      round = .data$round,
      pick_in_round = .data$pick,
      overall_pick = .data$overall,
      .athlete_id = id_text(.data$collegeAthleteId),
      .nfl_athlete_id = id_text(.data$nflAthleteId),
      .name = .data$name,
      national_football_league_club = .data$nflTeam,
      college_team = .data$collegeTeam,
      position = .data$position
    ) |>
    dplyr::left_join(
      slots,
      by = c("draft_year", "overall_pick")
    ) |>
    dplyr::mutate(
      .agree = name_agrees(.data$.name, .data$.nfl_name),
      sources_agree = dplyr::case_when(
        is.na(.data$.nfl_name) ~ NA,
        .data$.agree ~ TRUE,
        .default = FALSE
      )
    )
  # Selectee: the CFBD athlete, then (when the slot is verified) the slot's
  # gsis, the CFBD NFL athlete, then the slot's pfr and Sports Reference ids.
  candidates <- list(
    c(ns$athlete, fact$.athlete_id),
    c(ns$gsis, dplyr::if_else(fact$.agree, fact$nfl_gsis, NA_character_)),
    c(ns$nfl_athlete, fact$.nfl_athlete_id),
    c(ns$pfr, dplyr::if_else(fact$.agree, fact$nfl_pfr, NA_character_)),
    c(
      ns$sports_reference,
      dplyr::if_else(fact$.agree, fact$nfl_cfb, NA_character_)
    )
  )
  keys <- vapply(candidates, \(v) resolve(v[1], v[-1]), character(nrow(fact)))
  fact$selectee_person_key <- apply(keys, 1, \(k) dplyr::first(k[!is.na(k)]))
  # The nflverse person, recorded only when it is not the selectee.
  nfl_keys <- dplyr::coalesce(
    resolve(ns$gsis, fact$nfl_gsis),
    resolve(ns$pfr, fact$nfl_pfr),
    resolve(ns$sports_reference, fact$nfl_cfb)
  )
  fact$nflverse_selectee_person_key <- dplyr::if_else(
    !fact$.agree %in% TRUE,
    nfl_keys,
    NA_character_
  )
  side_words <- c(O = "offense", D = "defense", S = "special_teams")
  fact$side_of_ball <- unname(side_words[fact$.side])
  fact$age_at_draft <- fact$.age
  fact |>
    dplyr::select(
      -dplyr::starts_with("."),
      -"nfl_gsis",
      -"nfl_pfr",
      -"nfl_cfb",
      -"nfl_position",
      -"nfl_college"
    ) |>
    dplyr::relocate(
      "selectee_person_key",
      "nflverse_selectee_person_key",
      "sources_agree",
      .after = "overall_pick"
    ) |>
    dplyr::arrange(.data$draft_year, .data$overall_pick)
}
