# ==============================================================================
# Helpers for matching endorsers to the officeholder roster
# (data/lookups/reference/officeholders.csv). Need endorser_key() and
# key_surname() from scripts/functions/endorser_key.R.
#
# first_last_key(): reduce a key from endorser_key() to its first and last
#   words, without suffixes, so middle names and suffixes do not block a
#   match: "robert linligthgow livingston jr" -> "robert livingston".
#
# roster_spans(): one row per continuous time in one office. Consecutive
#   terms of one person in one office are merged when the next term starts
#   within gap_days of the previous end, so the days between a January 3 term
#   end and a later swearing-in do not count as out of office. A blank
#   end_date (still in office) becomes 9999-12-31. endorser_type is the office,
#   or "delegate" for non-voting House delegates.
#
# roster_names(): every name key a roster person can be matched by (from
#   full_name, first_name + last_name, nickname + last_name), with the state
#   and the surname key.
# ==============================================================================

first_last_key <- function(k) {
  suffixes <- c("jr", "sr", "ii", "iii", "iv")
  purrr::map_chr(stringr::str_split(k, " "), \(w) {
    w <- w[!is.na(w) & w != "" & !w %in% suffixes]
    if (length(w) == 0) NA_character_
    else if (length(w) == 1) w
    else paste(w[1], w[length(w)])
  })
}

roster_spans <- function(roster, gap_days = 7) {
  roster |>
    dplyr::mutate(
      endorser_type = dplyr::if_else(delegate == "TRUE", "delegate", office),
      start = as.Date(start_date),
      end   = dplyr::coalesce(as.Date(end_date), as.Date("9999-12-31"))
    ) |>
    dplyr::arrange(endorser_id, endorser_type, start) |>
    dplyr::group_by(endorser_id, endorser_type) |>
    dplyr::mutate(
      latest_end = dplyr::lag(cummax(as.numeric(end))),
      span = cumsum(is.na(latest_end) | as.numeric(start) > latest_end + gap_days)
    ) |>
    dplyr::group_by(endorser_id, endorser_type, span) |>
    dplyr::summarise(full_name = dplyr::first(full_name),
                     state     = dplyr::first(state),
                     start     = min(start),
                     end       = max(end),
                     .groups = "drop") |>
    dplyr::select(-span)
}

roster_names <- function(roster, nicknames) {
  people <- dplyr::distinct(roster, endorser_id, state, full_name,
                            first_name, last_name, nickname)
  dplyr::bind_rows(
    dplyr::mutate(people, name = full_name),
    dplyr::mutate(people, name = paste(first_name, last_name)),
    dplyr::mutate(dplyr::filter(people, !is.na(nickname)),
                  name = paste(nickname, last_name))
  ) |>
    dplyr::mutate(name_key = first_last_key(endorser_key(name, nicknames)),
                  surname  = key_surname(endorser_key(last_name, nicknames))) |>
    dplyr::filter(!is.na(name_key)) |>
    dplyr::distinct(endorser_id, state, name_key, surname)
}
