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
#' @return An integer season year.
#' @family shared helpers
#' @keywords internal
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
#' @return An integer draft year.
#' @family shared helpers
#' @keywords internal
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
#' @return Integer season year.
#' @family shared helpers
#' @export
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
#' @return Integer draft year.
#' @family shared helpers
#' @export
last_complete_nfl_draft <- function(as_of = Sys.Date()) {
  year <- as.integer(format(as_of, "%Y"))
  if (as_of >= as.Date(sprintf("%d-05-01", year))) {
    year
  } else {
    year - 1L
  }
}
