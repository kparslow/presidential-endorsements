# ==============================================================================
# match_to_roster()
#
# Give every corrected row of one source an endorser_id and endorser_type from
# the officeholder roster (data/lookups/reference/officeholders.csv). Called by
# the scripts in scripts/06_match/, one per source.
#
#   corrected     the source's corrected rows (data/06_corrected/), all columns
#                 read as text
#   review_path   the source's review file,
#                 data/lookups/crosswalks/match_<source>_review.csv
#   roster        officeholders.csv
#   nicknames     data/lookups/crosswalks/nicknames.csv
#   unattributed  data/lookups/reference/unattributed_endorsers.csv
#   desc_office   function turning endorser_description into the office it
#                 names ("governor", "us_senator", "us_representative" or NA);
#                 used only for the cross-check printed at the end
#   candidates    data/lookups/reference/candidates.csv (entry and exit dates
#                 narrow the window of undated rows)
#   match_date    optional: the date to match on, one per row, when it is not
#                 the date column (e.g. a date read from the evidence link);
#                 the date column itself is not changed
#   extra_review_paths  optional: other decision files with the review
#                 file's endorser, match_state and endorser_id columns (e.g.
#                 Source 4's scope identity review)
#
# Returns the corrected rows with three columns added:
#   endorser_id    roster ID (Bioguide or E#####) of the person, or a U##### ID
#                  for an endorser the sources do not name
#   endorser_type  office that person held on the endorsement date:
#                  "governor", "us_senator" or "us_representative"
#                  (non-voting delegates are "us_representative")
#   match_method   working field, dropped at final clean: "auto" or "review"
# Rows without an endorser_id are returned with it blank and counted in the
# Console; final clean requires every row to have one. Needs endorser_key(),
# key_surname() (endorser_key.R) and first_last_key(), roster_spans(),
# roster_names() (roster_match.R).
#
# How a row is matched:
#   1. Unattributed endorsers: a row that records several unnamed endorsers is
#      listed in unattributed_endorsers.csv with one U##### ID per endorser.
#      It is replaced by one row per ID, with source_row_key "<key>-1",
#      "<key>-2", ..., count 1 (when the source has a count column), and the
#      endorser_type from that file.
#   2. Name key: first and last word of the name, without suffixes
#      (first_last_key()), compared within the row's endorser_state
#      (nationwide when the row has no state).
#   3. Auto: exactly one roster person with that key held office on the
#      endorsement date, in exactly one office. An undated row is tested
#      against a window, January 1 two years before the contest year to the
#      end of the contest year, narrowed to the endorsee's candidacy (entry
#      to exit date in candidates.csv) where known: exactly one person with
#      that key held office during it, in exactly one office, and held that
#      office to the end of the window. Consecutive terms in one office count
#      as one span (roster_spans()). Auto matches are made first, also for
#      names that have a review decision.
#   4. Review decision: everything else is settled in the review file; an
#      undated row is tested against the same window. A dated row whose
#      decided person held no office on the date is matched as an
#      officeholder-elect when the date falls between a November general
#      election and the start of the term won in it (January of the next
#      year); endorser_type is the office won. These rows are listed in the
#      Console.
#
# Review file (Excel; save as CSV; re-run). One row per endorser + state.
#   possible_matches lists roster people with the same name key or the same
#   surname in that state, with their terms; when there are none, people in
#   office in the state with a similar surname (a likely misspelling). Enter
#   the roster endorser_id in the endorser_id column, or "none" if the person
#   is not in the roster (that row is then a source error: add it to the
#   corrections file).
#   A decision is applied only to rows on which that person held office, so a
#   father and son with the same name and state are kept apart, and only when
#   the person held office in the row's state (if it has one), so a wrong
#   state is corrected rather than carried through; other rows are listed in
#   the Console.
#   Decisions from the other sources' review files (match_*_review.csv in the
#   same folder, and any extra_review_paths) fill in lines that have none,
#   when those files agree; the copied_from column names the source. A row
#   without a state takes a decision made for the same name in any state,
#   when those decisions agree. Decisions in the file are never
#   overwritten, and keys no longer flagged stay in the file.
# ==============================================================================

match_to_roster <- function(corrected, review_path, roster, nicknames,
                            unattributed, desc_office, candidates,
                            match_date = NULL,
                            extra_review_paths = character()) {

  read_text <- function(path) {
    readr::read_csv(path, col_types = readr::cols(.default = readr::col_character()),
                    na = "")
  }
  stopifnot(!anyDuplicated(corrected$source_row_key))
  # Date used for matching: the endorsement date unless the source script
  # passes another (e.g. a date read from the evidence link)
  if (is.null(match_date)) match_date <- corrected$date
  stopifnot(length(match_date) == nrow(corrected))
  corrected$match_date <- match_date

  # ---- 1. Unattributed endorsers: one row per U##### ID ---------------------
  stopifnot(all(stringr::str_detect(unattributed$endorser_id, "^U\\d{5}$")),
            !anyDuplicated(unattributed[c("endorser_id", "source_row_key")]),
            all(unattributed$endorser_type %in%
                  c("governor", "us_senator", "us_representative")))
  unattr <- unattributed |>
    dplyr::filter(source_row_key %in% corrected$source_row_key) |>
    dplyr::left_join(dplyr::select(corrected, source_row_key,
                                   row_state = endorser_state),
                     by = "source_row_key") |>
    dplyr::arrange(source_row_key, endorser_id) |>
    dplyr::group_by(source_row_key) |>
    dplyr::mutate(new_key = paste0(source_row_key, "-", dplyr::row_number())) |>
    dplyr::ungroup()
  stopifnot(all(is.na(unattr$row_state) | unattr$state == unattr$row_state))

  # left_join() keeps the row order and repeats a row once per matching ID
  corrected <- corrected |>
    dplyr::left_join(dplyr::select(unattr, source_row_key, new_key),
                     by = "source_row_key", relationship = "one-to-many") |>
    dplyr::mutate(dplyr::across(dplyr::any_of("count"),
                                \(x) dplyr::if_else(is.na(new_key), x, "1")),
                  source_row_key = dplyr::coalesce(new_key, source_row_key)) |>
    dplyr::select(-new_key)
  stopifnot(!anyDuplicated(corrected$source_row_key))

  by_unattributed <- unattr |>
    dplyr::transmute(source_row_key = new_key, endorser_id, endorser_type,
                     match_method = "review")

  # ---- Roster ---------------------------------------------------------------
  # Spans in office; delegates are coded as representatives
  spans <- roster_spans(roster) |>
    dplyr::mutate(endorser_type = dplyr::if_else(endorser_type == "delegate",
                                                 "us_representative",
                                                 endorser_type))
  rnames <- roster_names(roster, nicknames)

  # ---- Keys, dates and windows ----------------------------------------------
  # Window for undated rows: January 1 two years before the contest year to
  # the end of the contest year, narrowed to the endorsee's candidacy (entry
  # to exit date in candidates.csv) where those dates are known. End is
  # exclusive, so the exit date is the window's last day.
  candidacy <- candidates |>
    dplyr::transmute(contest_id, endorsee = candidate,
                     entry = as.Date(entry_date),
                     exit_next = as.Date(exit_date) + 1)
  rows <- corrected |>
    dplyr::left_join(candidacy, by = c("contest_id", "endorsee"),
                     relationship = "many-to-one") |>
    dplyr::mutate(
      name_key    = first_last_key(endorser_key(endorser, nicknames)),
      surname     = key_surname(endorser_key(endorser, nicknames)),
      match_state = endorser_state,
      test_date   = as.Date(match_date),
      win_start   = as.Date(paste0(as.integer(year) - 2, "-01-01")),
      win_end     = as.Date(paste0(as.integer(year) + 1, "-01-01")),
      n_start     = pmax(win_start, entry, na.rm = TRUE),
      n_end       = pmin(win_end, exit_next, na.rm = TRUE),
      # keep the full window if the candidacy dates leave nothing of it
      ok          = n_start < n_end,
      win_start   = dplyr::if_else(ok, n_start, win_start),
      win_end     = dplyr::if_else(ok, n_end, win_end)) |>
    dplyr::select(source_row_key, endorser, match_state, contest_id, date,
                  name_key, surname, test_date, win_start, win_end) |>
    dplyr::filter(!source_row_key %in% by_unattributed$source_row_key)

  # Spans of the candidate people that cover each row's date (or overlap its
  # window). cand has columns source_row_key and endorser_id.
  in_office <- function(cand) {
    cand |>
      dplyr::inner_join(rows, by = "source_row_key") |>
      dplyr::inner_join(dplyr::select(spans, endorser_id, endorser_type,
                                      start, end),
                        by = "endorser_id", relationship = "many-to-many") |>
      dplyr::filter(dplyr::if_else(!is.na(test_date),
                                   start <= test_date & test_date < end,
                                   start < win_end & end > win_start)) |>
      dplyr::distinct(source_row_key, endorser_id, endorser_type)
  }

  # ---- Review decisions: this source's, then the other sources' -------------
  review_cols <- c("endorser", "match_state", "n_rows", "contests", "dates",
                   "possible_matches", "endorser_id", "copied_from")
  empty_review <- tibble::tibble(!!!setNames(rep(list(character()),
                                                 length(review_cols)),
                                             review_cols))
  review_old <- if (file.exists(review_path)) {
    dplyr::bind_rows(empty_review, read_text(review_path))
  } else empty_review
  ok_id <- function(id) is.na(id) | id %in% c("none", roster$endorser_id)
  stopifnot(all(ok_id(review_old$endorser_id)))

  own <- review_old |>
    dplyr::filter(!is.na(endorser_id)) |>
    dplyr::select(endorser, match_state, own_id = endorser_id)

  other_paths <- c(setdiff(
    list.files(dirname(review_path), "^match_.*_review\\.csv$", full.names = TRUE),
    review_path), extra_review_paths)
  prior <- purrr::map(other_paths, \(p) read_text(p) |>
                        dplyr::filter(!is.na(endorser_id)) |>
                        dplyr::transmute(endorser, match_state, endorser_id,
                                         from = stringr::str_remove_all(
                                           basename(p),
                                           "^match_|_review\\.csv$|\\.csv$"))) |>
    dplyr::bind_rows(tibble::tibble(endorser = character(),
                                    match_state = character(),
                                    endorser_id = character(),
                                    from = character())) |>
    dplyr::group_by(endorser, match_state) |>
    dplyr::filter(dplyr::n_distinct(endorser_id) == 1) |>
    dplyr::summarise(prior_id = dplyr::first(endorser_id),
                     prior_from = paste(sort(unique(from)), collapse = "; "),
                     .groups = "drop")
  stopifnot(all(ok_id(prior$prior_id)))

  # For a row without a state, a decision made for the same name in any
  # state, when those decisions agree
  prior_any_state <- prior |>
    dplyr::filter(prior_id != "none") |>
    dplyr::group_by(endorser) |>
    dplyr::filter(dplyr::n_distinct(prior_id) == 1) |>
    dplyr::summarise(prior_id_ns = dplyr::first(prior_id),
                     prior_from_ns = paste(sort(unique(prior_from)),
                                           collapse = "; "),
                     .groups = "drop")

  rows <- rows |>
    dplyr::left_join(own, by = c("endorser", "match_state")) |>
    dplyr::left_join(prior, by = c("endorser", "match_state")) |>
    dplyr::left_join(prior_any_state, by = "endorser") |>
    dplyr::mutate(
      prior_id   = dplyr::if_else(is.na(match_state) & is.na(prior_id),
                                  prior_id_ns, prior_id),
      prior_from = dplyr::if_else(is.na(match_state) & is.na(prior_from),
                                  prior_from_ns, prior_from),
      decided_id = dplyr::coalesce(own_id, prior_id)) |>
    dplyr::select(-prior_id_ns, -prior_from_ns)

  # ---- 3. Auto: name match --------------------------------------------------
  # Within the state; nationwide for rows without a state
  name_cand <- dplyr::bind_rows(
    rows |>
      dplyr::filter(!is.na(match_state)) |>
      dplyr::inner_join(dplyr::distinct(rnames, endorser_id, state, name_key),
                        by = c("name_key", "match_state" = "state"),
                        relationship = "many-to-many"),
    rows |>
      dplyr::filter(is.na(match_state)) |>
      dplyr::inner_join(dplyr::distinct(rnames, endorser_id, name_key),
                        by = "name_key", relationship = "many-to-many")) |>
    dplyr::distinct(source_row_key, endorser_id)
  name_hits <- in_office(name_cand)

  one_hit <- name_hits |>
    dplyr::group_by(source_row_key) |>
    dplyr::filter(dplyr::n_distinct(endorser_id) == 1, dplyr::n() == 1) |>
    dplyr::ungroup()
  # Undated rows: only when that office was held to the end of the window
  whole_window <- one_hit |>
    dplyr::inner_join(dplyr::filter(rows, is.na(test_date)) |>
                        dplyr::select(source_row_key, win_start, win_end),
                      by = "source_row_key") |>
    dplyr::inner_join(dplyr::select(spans, endorser_id, endorser_type,
                                    start, end),
                      by = c("endorser_id", "endorser_type"),
                      relationship = "many-to-many") |>
    dplyr::filter(end >= win_end) |>
    dplyr::distinct(source_row_key)
  by_auto <- one_hit |>
    dplyr::filter(source_row_key %in%
                    c(rows$source_row_key[!is.na(rows$test_date)],
                      whole_window$source_row_key)) |>
    dplyr::transmute(source_row_key, endorser_id, endorser_type,
                     match_method = "auto")

  # ---- 4. Rows with a review decision (rows not matched automatically) ------
  # The decided person must have held office on the date (or in the window)
  # and, when the row has a state, in that state
  person_states <- dplyr::distinct(roster, endorser_id, state)
  decided_rows <- rows |>
    dplyr::filter(!is.na(decided_id), decided_id != "none",
                  !source_row_key %in% by_auto$source_row_key) |>
    dplyr::transmute(source_row_key, endorser_id = decided_id)
  state_ok <- function(h) {
    h |>
      dplyr::left_join(dplyr::select(rows, source_row_key, match_state),
                       by = "source_row_key") |>
      dplyr::filter(is.na(match_state) |
                      paste(endorser_id, match_state) %in%
                      paste(person_states$endorser_id, person_states$state))
  }
  by_review <- decided_rows |>
    in_office() |>
    state_ok() |>
    dplyr::add_count(source_row_key, name = "n_types") |>
    dplyr::filter(n_types == 1) |>
    dplyr::transmute(source_row_key, endorser_id, endorser_type,
                     match_method = "review")

  # Officeholders-elect: a dated row whose decided person held no office on
  # the date but had won a November general election for a term starting the
  # next January. endorser_type is the office they were elected to.
  election_day <- function(year) {
    nov1 <- as.Date(sprintf("%d-11-01", year))   # sprintf keeps length 0
    first_monday <- nov1 + (8 - as.integer(format(nov1, "%u"))) %% 7
    first_monday + 1
  }
  elect <- decided_rows |>
    dplyr::filter(!source_row_key %in% by_review$source_row_key) |>
    dplyr::anti_join(in_office(decided_rows), by = "source_row_key") |>
    dplyr::inner_join(dplyr::select(rows, source_row_key, test_date),
                      by = "source_row_key") |>
    dplyr::filter(!is.na(test_date)) |>
    dplyr::inner_join(dplyr::select(spans, endorser_id, endorser_type, start),
                      by = "endorser_id", relationship = "many-to-many") |>
    dplyr::filter(format(start, "%m") == "01",
                  test_date >= election_day(as.integer(format(start, "%Y")) - 1),
                  test_date < start) |>
    state_ok() |>
    dplyr::distinct(source_row_key, endorser_id, endorser_type) |>
    dplyr::add_count(source_row_key, name = "n_types") |>
    dplyr::filter(n_types == 1) |>
    dplyr::transmute(source_row_key, endorser_id, endorser_type,
                     match_method = "review")
  if (nrow(elect) > 0) {
    cat("\n=== Matched as officeholders-elect (elected, not yet sworn in) ===\n")
    print(dplyr::left_join(elect, dplyr::select(rows, source_row_key, endorser,
                                                date),
                           by = "source_row_key") |>
            dplyr::select(source_row_key, endorser, date, endorser_id,
                          endorser_type), n = Inf)
  }
  by_review <- dplyr::bind_rows(by_review, elect)

  matched <- dplyr::bind_rows(by_auto, by_review, by_unattributed)
  stopifnot(!anyDuplicated(matched$source_row_key))

  # ---- Review file ----------------------------------------------------------
  # Lines are written for rows not matched automatically that have no decision
  # in this source's file (those copied from another source included)
  needs_review <- rows |>
    dplyr::filter(is.na(own_id), !source_row_key %in% by_auto$source_row_key)
  name_cand <- dplyr::semi_join(name_cand, needs_review, by = "source_row_key")

  # Possible matches: people with the same name key or the same surname in the
  # state who held office on the date (or in the window), plus everyone with
  # the same name key whatever their dates (e.g. a father out of office).
  sur_cand <- needs_review |>
    dplyr::inner_join(dplyr::distinct(rnames, endorser_id, state, surname),
                      by = c("surname", "match_state" = "state"),
                      relationship = "many-to-many") |>
    dplyr::distinct(source_row_key, endorser_id)
  possible <- dplyr::bind_rows(
    in_office(dplyr::bind_rows(name_cand, sur_cand)) |>
      dplyr::distinct(source_row_key, endorser_id),
    name_cand) |>
    dplyr::distinct()

  # Rows still without a possible match (usually a misspelled surname): people
  # in office in the state whose surname, written without spaces, is within
  # two letters of the row's surname or contains it ("Coehlo" -> Coelho,
  # "Bono" -> Bono Mack, "DeLugo" -> de Lugo).
  roster_surnames <- roster |>
    dplyr::distinct(endorser_id, state, last_name) |>
    dplyr::mutate(last_key = stringr::str_remove_all(
      endorser_key(last_name, nicknames), " "))
  similar <- needs_review |>
    dplyr::anti_join(possible, by = "source_row_key") |>
    dplyr::filter(!is.na(surname)) |>
    dplyr::select(source_row_key, match_state, surname) |>
    dplyr::inner_join(roster_surnames, by = c("match_state" = "state"),
                      relationship = "many-to-many") |>
    dplyr::filter(vapply(seq_along(surname),
                         \(i) utils::adist(surname[i], last_key[i])[1, 1] <= 2,
                         logical(1)) |
                    stringr::str_detect(last_key, stringr::fixed(surname))) |>
    dplyr::distinct(source_row_key, endorser_id) |>
    in_office() |>
    dplyr::distinct(source_row_key, endorser_id)
  possible <- dplyr::bind_rows(possible, similar)

  fmt_terms <- spans |>
    dplyr::filter(endorser_id %in% possible$endorser_id) |>
    dplyr::arrange(endorser_id, start) |>
    dplyr::group_by(endorser_id) |>
    dplyr::summarise(
      txt = paste0(dplyr::first(endorser_id), " ", dplyr::first(full_name),
                   " (", dplyr::first(state), "): ",
                   paste0(endorser_type, " ", start, " to ",
                          dplyr::if_else(end == as.Date("9999-12-31"), "",
                                         format(end)), collapse = "; ")),
      .groups = "drop")

  review_now <- needs_review |>
    dplyr::left_join(possible, by = "source_row_key") |>
    dplyr::left_join(fmt_terms, by = "endorser_id") |>
    dplyr::group_by(endorser, match_state) |>
    dplyr::summarise(
      n_rows   = as.character(dplyr::n_distinct(source_row_key)),
      contests = paste(sort(unique(contest_id)), collapse = "; "),
      dates    = paste(sort(unique(dplyr::coalesce(date, "no date"))),
                       collapse = "; "),
      possible_matches = paste(sort(unique(stats::na.omit(txt))),
                               collapse = " | "),
      endorser_id = dplyr::first(prior_id),
      copied_from = dplyr::first(prior_from),
      .groups = "drop")

  # Keys already decided stay in the file with their decision
  review_kept <- dplyr::semi_join(review_old, own,
                                  by = c("endorser", "match_state"))
  review_gone <- review_old |>
    dplyr::filter(is.na(endorser_id)) |>
    dplyr::anti_join(review_now, by = c("endorser", "match_state"))
  if (nrow(review_gone) > 0) {
    cat("\n=== Review keys no longer flagged (kept in the file) ===\n")
    print(dplyr::select(review_gone, endorser, match_state), n = Inf)
  }
  readr::write_excel_csv(
    dplyr::bind_rows(review_kept, review_now, review_gone) |>
      dplyr::select(dplyr::all_of(review_cols)) |>
      dplyr::arrange(match_state, endorser),
    review_path, na = "")

  # ---- Decisions that did not apply -----------------------------------------
  not_applied <- rows |>
    dplyr::filter(!is.na(decided_id), !source_row_key %in% matched$source_row_key)
  if (nrow(not_applied) > 0) {
    cat("\n=== Rows whose review decision did not apply ===\n",
        "(\"none\": add a correction; an ID: that person was not in office on",
        "the date (or in the window of an undated row), held two offices, or",
        "held office in another state than the row's: correct the state)\n")
    print(dplyr::select(not_applied, source_row_key, endorser, match_state,
                        date, decided_id), n = Inf)
  }

  # ---- Cross-check with the source's description ----------------------------
  mismatch <- corrected |>
    dplyr::inner_join(matched, by = "source_row_key") |>
    dplyr::filter(desc_office(endorser_description) != endorser_type)
  cat("\n=== Office in the description differs from the roster:",
      nrow(mismatch), "rows ===\n")
  if (nrow(mismatch) > 0) {
    print(dplyr::select(mismatch, source_row_key, endorser, endorser_state,
                        date, endorser_description, endorser_type), n = Inf)
  }

  # ---- Result ---------------------------------------------------------------
  out <- dplyr::left_join(dplyr::select(corrected, -match_date), matched,
                          by = "source_row_key")
  stopifnot(nrow(out) == nrow(corrected))

  cat("\n=== Rows by match_method ===\n")
  print(dplyr::count(out, match_method))
  cat("\n=== Review lines without a decision:", sum(is.na(review_now$endorser_id)),
      "| newly copied from other sources:", sum(!is.na(review_now$copied_from)),
      "| rows without endorser_id:", sum(is.na(out$endorser_id)), "===\n")

  out
}
