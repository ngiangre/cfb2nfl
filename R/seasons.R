# Season calendar: which college season and NFL draft are current or complete
# on a date. Pure functions of the date, shared by the pipeline, the refresh
# selector (refresh.R) and the cards.

#' Current college football season
#'
#' The CFBD season is the calendar year the season starts in. The season
#' changes on August 1, so January bowls and the national championship belong
#' to the prior season, and July 31 is still the old season.
#'
#' @param date A date (or anything [as.Date()] accepts).
#'
#' @return A single integer: the college season under way on `date` (the
#'   calendar year, or the year before until August 1).
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' current_season(as.Date("2026-01-12")) # the national championship: 2025
#' current_season(as.Date("2026-08-01"))
#' }
current_season <- function(date = Sys.Date()) {
  d <- as.POSIXlt(as.Date(date))
  year <- d$year + 1900L
  as.integer(if (d$mon + 1L >= 8L) year else year - 1L)
}

#' Most recently completed NFL draft year
#'
#' Draft-keyed sources (picks, NFL draft picks, combine) are keyed by draft
#' year. The draft is in late April, so the new draft year takes over on May 1.
#' Refreshing before that would pull a draft that has not happened yet.
#'
#' @param date A date (or anything [as.Date()] accepts).
#'
#' @return A single integer: the year of the most recent NFL draft held by
#'   `date` (the calendar year from May 1, the year before until then).
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' draft_season(as.Date("2026-04-20"))
#' draft_season(as.Date("2026-05-01"))
#' }
draft_season <- function(date = Sys.Date()) {
  d <- as.POSIXlt(as.Date(date))
  year <- d$year + 1900L
  as.integer(if (d$mon + 1L >= 5L) year else year - 1L)
}

#' Last complete college football season as of a date
#'
#' A season (Aug–Jan) is treated as complete once the data refresh date is past
#' March 1 of the following year (post-bowl buffer). Used by the `_meta` table
#' so out-of-time logic can stop at a defensible boundary instead of the raw
#' max season (which may be in progress).
#'
#' @param as_of Reference date.
#'
#' @return A single integer: the latest college season whose bowls are over
#'   by `as_of` (last year's from March 1, otherwise the one before).
#' @seealso [build_meta()], which records it in the DuckDB `_meta` table.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' # Until March 1 the 2025 season is still settling, so 2024 is the last complete.
#' last_complete_cfb_season(as.Date("2026-02-15"))
#' last_complete_cfb_season(as.Date("2026-03-01"))
#' }
last_complete_cfb_season <- function(as_of = Sys.Date()) {
  year <- as.integer(format(as_of, "%Y"))
  if (as_of >= as.Date(sprintf("%d-03-01", year))) {
    year - 1L
  } else {
    year - 2L
  }
}

#' Last complete NFL draft as of a date
#'
#' The NFL draft is held in late April, so the draft of year Y (the one after
#' college season Y - 1) is complete from May 1 of Y. Callers compare the
#' result to a draft year. Entry-year NFL labels for that class (rookie
#' roster, rookie games) are partial until its first NFL season ends.
#'
#' @param as_of Reference date.
#'
#' @return A single integer: the latest draft year held by `as_of` (this year
#'   from May 1, otherwise last year).
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' last_complete_nfl_draft(as.Date("2026-04-30"))
#' last_complete_nfl_draft(as.Date("2026-05-01"))
#' }
last_complete_nfl_draft <- function(as_of = Sys.Date()) {
  year <- as.integer(format(as_of, "%Y"))
  if (as_of >= as.Date(sprintf("%d-05-01", year))) {
    year
  } else {
    year - 1L
  }
}
