# =============================================================================
# match_source1_party_decides.R
#
# Purpose: Give every corrected Source 1 (Cohen et al. 2008, The Party
#          Decides) row an endorser_id and endorser_type from the officeholder
#          roster.
#
# Input:  data/06_corrected/source1_party_decides_corrected.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/crosswalks/nicknames.csv
#         data/lookups/reference/unattributed_endorsers.csv
#         data/lookups/crosswalks/match_source1_party_decides_review.csv
#         (written by this script and edited in Excel)
# Output: data/07_matched/source1_party_decides_matched.csv
#
# Columns added:
#   endorser_id    roster ID (Bioguide or E#####) of the person, or a
#                  U##### ID for an endorser the sources do not name
#   endorser_type  office that person held on the endorsement date:
#                  "governor", "us_senator" or "us_representative"
#                  (non-voting delegates are "us_representative")
#   match_method   working field, dropped at final clean: "auto" or "review"
#
# How a row is matched:
#   1. Name key: first and last word of the name, without suffixes
#      (first_last_key()), compared within the row's endorser_state.
#   2. Auto: exactly one roster person with that key and state held office on
#      the endorsement date, in exactly one office. Consecutive terms in one
#      office count as one span (roster_spans()).
#      Auto matches are made first, also for names that have a review
#      decision, so a decision only settles the rows that were flagged.
#   3. Everything else goes to review: no person in office on the date,
#      several people, one person in two offices on the date, or no date.
#
# Review file (Excel; save as CSV; re-run). One row per endorser + state.
#   possible_matches lists roster people with the same name key or the same
#   surname in that state, with their terms; when there are none, people in
#   office in the state with a similar surname (a likely misspelling). Enter the roster endorser_id in
#   the endorser_id column, or "none" if the person is not in the roster
#   (that row is then a source error: add it to the corrections file).
#   A decision is applied only to rows on which that person held office, so a
#   father and son with the same name and state are kept apart; other rows
#   with that name are listed in the Console. Decisions are never
#   overwritten, and keys no longer flagged stay in the file.
#
# Unattributed endorsers: a row that records several unnamed endorsers is
# listed in unattributed_endorsers.csv with one U##### ID per endorser. It is
# replaced by one row per ID, with source_row_key "<key>-1", "<key>-2", ...,
# count 1, and the endorser_type from that file; it is not matched by name.
#
# Rows without an endorser_id are written with it blank and counted in the
# Console; final clean requires every row to have one.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")
source("scripts/functions/endorser_key.R")
source("scripts/functions/roster_match.R")

in_path     <- file.path(dir_corrected, "source1_party_decides_corrected.csv")
review_path <- file.path(dir_crosswalk, "match_source1_party_decides_review.csv")
out_path    <- file.path(dir_matched, "source1_party_decides_matched.csv")

dir.create(dir_matched, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
corrected <- read_text(in_path)
stopifnot(nrow(corrected) == 1369, !anyDuplicated(corrected$source_row_key))

roster    <- read_text(file.path(dir_reference, "officeholders.csv"))
unattributed <- read_text(file.path(dir_reference, "unattributed_endorsers.csv"))
nicknames <- read_text(file.path(dir_crosswalk, "nicknames.csv"))

# ---- Unattributed endorsers: one row per U##### ID ---------------------------
unattr <- unattributed |>
  filter(source_row_key %in% corrected$source_row_key) |>
  arrange(source_row_key, endorser_id) |>
  group_by(source_row_key) |>
  mutate(new_key = paste0(source_row_key, "-", row_number())) |>
  ungroup()
stopifnot(all(str_detect(unattributed$endorser_id, "^U\\d{5}$")),
          !anyDuplicated(unattributed[c("endorser_id", "source_row_key")]),
          all(unattributed$endorser_type %in%
                c("governor", "us_senator", "us_representative")))

# left_join() keeps the row order and repeats a row once per matching ID
corrected <- corrected |>
  left_join(select(unattr, source_row_key, new_key), by = "source_row_key",
            relationship = "one-to-many") |>
  mutate(count = if_else(is.na(new_key), count, "1"),
         source_row_key = coalesce(new_key, source_row_key)) |>
  select(-new_key)
stopifnot(!anyDuplicated(corrected$source_row_key))

by_unattributed <- unattr |>
  transmute(source_row_key = new_key, endorser_id, endorser_type,
            match_method = "review")

# Spans in office; delegates are coded as representatives
spans <- roster_spans(roster) |>
  mutate(endorser_type = if_else(endorser_type == "delegate",
                                 "us_representative", endorser_type))
rnames <- roster_names(roster, nicknames)

# ---- Keys, dates and windows ------------------------------------------------
# Undated rows are tested against a window: January 1 two years before the
# contest year to the end of the contest year (end exclusive).
rows <- corrected |>
  mutate(name_key    = first_last_key(endorser_key(endorser, nicknames)),
         surname     = key_surname(endorser_key(endorser, nicknames)),
         match_state = endorser_state,
         test_date   = as.Date(date),
         win_start   = as.Date(paste0(as.integer(year) - 2, "-01-01")),
         win_end     = as.Date(paste0(as.integer(year) + 1, "-01-01"))) |>
  select(source_row_key, endorser, match_state, contest_id, date,
         name_key, surname, test_date, win_start, win_end) |>
  filter(!source_row_key %in% by_unattributed$source_row_key)

# Spans of the candidate people that cover each row's date (or overlap its
# window). cand has columns source_row_key and endorser_id.
in_office <- function(cand) {
  cand |>
    inner_join(rows, by = "source_row_key") |>
    inner_join(select(spans, endorser_id, endorser_type, start, end),
               by = "endorser_id", relationship = "many-to-many") |>
    filter(if_else(!is.na(test_date),
                   start <= test_date & test_date < end,
                   start < win_end & end > win_start)) |>
    distinct(source_row_key, endorser_id, endorser_type)
}

# ---- Review decisions entered so far ----------------------------------------
review_cols <- c("endorser", "match_state", "n_rows", "contests", "dates",
                 "possible_matches", "endorser_id")
review_old <- if (file.exists(review_path)) read_text(review_path) else
  tibble(!!!setNames(rep(list(character()), length(review_cols)), review_cols))
stopifnot(all(is.na(review_old$endorser_id) |
              review_old$endorser_id %in% c("none", roster$endorser_id)))

decided <- review_old |>
  filter(!is.na(endorser_id)) |>
  select(endorser, match_state, decided_id = endorser_id)
rows <- left_join(rows, decided, by = c("endorser", "match_state"))

# ---- Auto: name match ------------------------------------------------------
name_cand <- rows |>
  inner_join(distinct(rnames, endorser_id, state, name_key),
             by = c("name_key", "match_state" = "state"),
             relationship = "many-to-many") |>
  distinct(source_row_key, endorser_id)
name_hits <- in_office(name_cand)

by_auto <- name_hits |>
  group_by(source_row_key) |>
  filter(n_distinct(endorser_id) == 1, n() == 1) |>
  ungroup() |>
  semi_join(filter(rows, !is.na(test_date)), by = "source_row_key") |>
  transmute(source_row_key, endorser_id, endorser_type, match_method = "auto")

# ---- Rows with a review decision (rows not matched automatically) -----------
dec_hits <- rows |>
  filter(!is.na(decided_id), decided_id != "none",
         !source_row_key %in% by_auto$source_row_key) |>
  transmute(source_row_key, endorser_id = decided_id) |>
  in_office()

by_review <- dec_hits |>
  add_count(source_row_key, name = "n_types") |>
  filter(n_types == 1) |>
  transmute(source_row_key, endorser_id, endorser_type, match_method = "review")

matched <- bind_rows(by_auto, by_review, by_unattributed)
stopifnot(!anyDuplicated(matched$source_row_key))

# ---- Review file ------------------------------------------------------------
needs_review <- rows |>
  filter(is.na(decided_id), !source_row_key %in% matched$source_row_key)
name_cand <- semi_join(name_cand, needs_review, by = "source_row_key")

# Possible matches: people with the same name key or the same surname in the
# state who held office on the date (or in the window), plus everyone with
# the same name key whatever their dates (e.g. a father out of office).
sur_cand <- needs_review |>
  inner_join(distinct(rnames, endorser_id, state, surname),
             by = c("surname", "match_state" = "state"),
             relationship = "many-to-many") |>
  distinct(source_row_key, endorser_id)
possible <- bind_rows(in_office(bind_rows(name_cand, sur_cand)) |>
                        distinct(source_row_key, endorser_id),
                      name_cand) |>
  semi_join(needs_review, by = "source_row_key") |>
  distinct()

# Rows still without a possible match (usually a misspelled surname): people
# in office in the state whose surname, written without spaces, is within two
# letters of the row's surname or contains it ("Coehlo" -> Coelho,
# "Bono" -> Bono Mack, "DeLugo" -> de Lugo).
roster_surnames <- roster |>
  distinct(endorser_id, state, last_name) |>
  mutate(last_key = str_remove_all(endorser_key(last_name, nicknames), " "))
no_possible <- anti_join(needs_review, possible, by = "source_row_key")
similar <- no_possible |>
  select(source_row_key, match_state, surname) |>
  inner_join(roster_surnames, by = c("match_state" = "state"),
             relationship = "many-to-many") |>
  filter(vapply(seq_along(surname),
                \(i) utils::adist(surname[i], last_key[i])[1, 1] <= 2,
                logical(1)) |
           str_detect(last_key, fixed(surname))) |>
  distinct(source_row_key, endorser_id) |>
  in_office() |>
  distinct(source_row_key, endorser_id)
possible <- bind_rows(possible, similar)

fmt_terms <- spans |>
  filter(endorser_id %in% possible$endorser_id) |>
  arrange(endorser_id, start) |>
  group_by(endorser_id) |>
  summarise(txt = paste0(first(endorser_id), " ", first(full_name), " (",
                         first(state), "): ",
                         paste0(endorser_type, " ", start, " to ",
                                if_else(end == as.Date("9999-12-31"), "",
                                        format(end)), collapse = "; ")),
            .groups = "drop")

review_now <- needs_review |>
  left_join(possible, by = "source_row_key") |>
  left_join(fmt_terms, by = "endorser_id") |>
  group_by(endorser, match_state) |>
  summarise(n_rows   = as.character(n_distinct(source_row_key)),
            contests = paste(sort(unique(contest_id)), collapse = "; "),
            dates    = paste(sort(unique(coalesce(date, "no date"))),
                             collapse = "; "),
            possible_matches = paste(sort(unique(na.omit(txt))), collapse = " | "),
            .groups = "drop") |>
  mutate(endorser_id = NA_character_)

# Keys already decided stay in the file with their decision
review_kept <- semi_join(review_old, decided, by = c("endorser", "match_state"))
review_gone <- review_old |>
  filter(is.na(endorser_id)) |>
  anti_join(review_now, by = c("endorser", "match_state"))
if (nrow(review_gone) > 0) {
  cat("\n=== Review keys no longer flagged (kept in the file) ===\n")
  print(select(review_gone, endorser, match_state), n = Inf)
}
write_excel_csv(bind_rows(review_kept, review_now, review_gone) |>
                  select(all_of(review_cols)) |>
                  arrange(match_state, endorser),
                review_path, na = "")

# ---- Decisions that did not apply -------------------------------------------
not_applied <- rows |>
  filter(!is.na(decided_id), !source_row_key %in% matched$source_row_key)
if (nrow(not_applied) > 0) {
  cat("\n=== Rows whose review decision did not apply ===\n",
      "(\"none\": add a correction; an ID: that person was not in office on",
      "the date (or in the window of an undated row), or held two offices)\n")
  print(select(not_applied, source_row_key, endorser, match_state, date,
               decided_id), n = Inf)
}

# ---- Cross-check with the source's description ------------------------------
desc_office <- function(d) {
  case_when(str_detect(d, "^Governor") ~ "governor",
            str_detect(d, "^U\\.S\\. Senator") ~ "us_senator",
            str_detect(d, "^U\\.S\\. rep|[Dd]elegate to Congress") ~ "us_representative")
}
mismatch <- corrected |>
  inner_join(matched, by = "source_row_key") |>
  filter(desc_office(endorser_description) != endorser_type)
cat("\n=== Office in the description differs from the roster:",
    nrow(mismatch), "rows ===\n")
if (nrow(mismatch) > 0) {
  print(select(mismatch, source_row_key, endorser, endorser_state, date,
               endorser_description, endorser_type), n = Inf)
}

# ---- Write ------------------------------------------------------------------
out <- corrected |>
  left_join(matched, by = "source_row_key")
stopifnot(nrow(out) == nrow(corrected))

cat("\n=== Rows by match_method ===\n")
print(count(out, match_method))
cat("\n=== Review keys without a decision:", nrow(review_now),
    "| rows without endorser_id:", sum(is.na(out$endorser_id)), "===\n")

write_csv(out, out_path, na = "")
