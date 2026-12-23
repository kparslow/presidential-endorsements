# =============================================================================
# final_clean_source1_party_decides.R
#
# Purpose: Final clean of Source 1 (Cohen et al. 2008, The Party Decides):
#          the matched rows with the endorser's standardized name, and state,
#          district and description filled from the officeholder roster where
#          the source leaves them blank.
#
# Input:  data/07_matched/source1_party_decides_matched.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/unattributed_endorsers.csv
#         data/lookups/reference/candidates.csv
#         data/lookups/reference/state_codes.csv (region)
# Output: data/08_source_final/source1_party_decides_final.csv
#
# Steps:
#   1. Roster term. Each row is tied to one roster term of its endorser_id in
#      its endorser_type (non-voting delegates are "us_representative"):
#        - dated row: the term that covers the endorsement date;
#        - officeholder-elect (no term covers the date): the term won, the
#          first one starting after the date;
#        - undated row: the terms overlapping the contest window used at
#          Match (January 1 two years before the contest year to the end of
#          the contest year, narrowed to the endorsee's candidacy), used
#          only when they agree on state, district and delegate status.
#      Unattributed endorsers (U#####) take their state from
#      unattributed_endorsers.csv and have no district.
#   2. Name. endorser becomes the roster's standardized_name; the name as the
#      source writes it moves to src_endorser_raw. Unattributed endorsers are
#      named "Unidentified <office> (<state>) <n>".
#   3. From the term: blank endorser_state filled (the source's states are
#      not changed) and district for representatives. endorser_description
#      is recoded to the labels the other sources use ("Governor",
#      "U.S. Senator", "U.S. Representative", or "Delegate to Congress" for
#      non-voting delegates); Source 1's own text, which also names
#      leadership roles (e.g. "U.S. rep., House Majority Whip") used for
#      Appendix B weights, is kept in src_endorser_description.
#   4. Recoded from reference tables, with the source's values kept as src_
#      columns:
#        endorser_region         region of endorser_state in state_codes.csv
#                                (src_endorser_region)
#        home_state_endorsement  TRUE when endorser_state is the endorsee's
#                                home_state in candidates.csv
#                                (src_home_state_endorsement)
#   5. endorsement_evidence is added as NA: Source 1 gives no per-row
#      evidence.
#   6. match_method, a working field of the Match stage, is dropped.
#   7. Switches. previous_endorsee and switch_type for each endorsement, from
#      the endorser's rows (same endorser_id, same contest) in order:
#        - row a comes before row r when a's date is earlier; on the same
#          day, when a's candidate left the race first (exit_date in
#          candidates.csv; the nominee, with no exit date, leaves last);
#        - previous_endorsee is the candidate of the latest earlier row, NA
#          for the endorser's first endorsement or when the latest earlier
#          row names r's own candidate;
#        - switch_type is "after_exit" when r is dated on or after the
#          previous endorsee's exit_date, or when the previous endorsee never
#          entered the race (declared = FALSE in candidates.csv: William
#          Armstrong, 1988R; Dave McCurdy, 1992D); otherwise "defection".
#          Source 1 has no withdrawals, so "after_withdrawal" does not occur.
#      Unattributed endorsers (U#####) are each a different person and get
#      no switches. Every endorser with more than one endorsement in a
#      contest is printed with the coding, for checking.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")

in_path  <- file.path(dir_matched, "source1_party_decides_matched.csv")
out_path <- file.path(dir_source_final, "source1_party_decides_final.csv")

dir.create(dir_source_final, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
matched <- read_text(in_path)
stopifnot(nrow(matched) == 1375, !anyDuplicated(matched$source_row_key),
          !anyNA(matched$endorser_id), !anyNA(matched$endorser_type))

roster       <- read_text(file.path(dir_reference, "officeholders.csv"))
unattributed <- read_text(file.path(dir_reference, "unattributed_endorsers.csv"))
candidates   <- read_text(file.path(dir_reference, "candidates.csv"))
state_codes  <- read_text(file.path(dir_reference, "state_codes.csv"))

# ---- 1. Roster term ---------------------------------------------------------
terms <- roster |>
  transmute(endorser_id, endorser_type = office, standardized_name,
            term_state = state, term_district = district,
            delegate = delegate == "TRUE",
            start = as.Date(start_date),
            end = coalesce(as.Date(end_date), as.Date("9999-12-31")))

candidacy <- candidates |>
  transmute(contest_id, endorsee = candidate, entry = as.Date(entry_date),
            exit_next = as.Date(exit_date) + 1)

rows <- matched |>
  filter(!str_detect(endorser_id, "^U\\d{5}$")) |>
  left_join(candidacy, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  transmute(source_row_key, endorser_id, endorser_type,
            test_date = as.Date(date),
            win_start = as.Date(paste0(as.integer(year) - 2, "-01-01")),
            win_end   = as.Date(paste0(as.integer(year) + 1, "-01-01")),
            n_start = pmax(win_start, entry, na.rm = TRUE),
            n_end   = pmin(win_end, exit_next, na.rm = TRUE),
            win_start = if_else(n_start < n_end, n_start, win_start),
            win_end   = if_else(n_start < n_end, n_end, win_end)) |>
  inner_join(terms, by = c("endorser_id", "endorser_type"),
             relationship = "many-to-many")

on_date <- rows |>
  filter(!is.na(test_date), start <= test_date, test_date < end)
elect <- rows |>
  filter(!is.na(test_date), test_date < start,
         !source_row_key %in% on_date$source_row_key) |>
  group_by(source_row_key) |>
  slice_min(start, n = 1) |>
  ungroup()
undated <- rows |>
  filter(is.na(test_date), start < win_end, end > win_start) |>
  group_by(source_row_key) |>
  filter(n_distinct(term_state) == 1, n_distinct(term_district) == 1,
         n_distinct(delegate) == 1) |>
  slice_min(start, n = 1) |>
  ungroup()

term <- bind_rows(on_date, elect, undated) |>
  select(source_row_key, standardized_name, term_state, term_district,
         delegate)
stopifnot(!anyDuplicated(term$source_row_key))

# Unattributed endorsers: state from their file, numbered within each row
unattr <- matched |>
  filter(str_detect(endorser_id, "^U\\d{5}$")) |>
  select(source_row_key, endorser_id, endorser_type) |>
  left_join(select(unattributed, endorser_id, source_row_key_u = source_row_key,
                   term_state = state),
            by = "endorser_id", relationship = "many-to-many") |>
  filter(str_starts(source_row_key, fixed(source_row_key_u))) |>
  mutate(office_label = case_when(
           endorser_type == "governor"   ~ "Governor",
           endorser_type == "us_senator" ~ "U.S. Senator",
           .default = "U.S. Representative"),
         n = str_extract(source_row_key, "\\d+$"),
         standardized_name = paste0("Unidentified ", office_label, " (",
                                    term_state, ") ", n),
         term_district = NA_character_, delegate = FALSE) |>
  select(source_row_key, standardized_name, term_state, term_district,
         delegate)

term <- bind_rows(term, unattr)
no_term <- anti_join(matched, term, by = "source_row_key")
if (nrow(no_term) > 0) {
  cat("\n=== Rows without a single roster term (name kept; no fills) ===\n")
  print(select(no_term, source_row_key, endorser, endorser_id, date),
        n = Inf)
}

# ---- 2-6. Name, blanks, recodes, working field ------------------------------
regions <- state_codes |>
  distinct(state_code, region) |>
  rename(endorser_state = state_code, region_ref = region)
stopifnot(!anyDuplicated(regions$endorser_state))
home_states <- candidates |>
  transmute(contest_id, endorsee = candidate, home_state)

final <- matched |>
  left_join(term, by = "source_row_key") |>
  mutate(
    src_endorser_raw = endorser,
    endorser = coalesce(standardized_name, endorser),
    filled_state = is.na(endorser_state) & !is.na(term_state),
    endorser_state = coalesce(endorser_state, term_state),
    district = if_else(endorser_type == "us_representative", term_district,
                       NA_character_),
    src_endorser_description = endorser_description,
    endorser_description = case_when(
      endorser_type == "governor"   ~ "Governor",
      endorser_type == "us_senator" ~ "U.S. Senator",
      delegate                      ~ "Delegate to Congress",
      .default                      = "U.S. Representative"),
    filled_desc = endorser_description != coalesce(src_endorser_description,
                                                   "")) |>
  relocate(src_endorser_raw, .after = endorser) |>
  relocate(src_endorser_description, .after = endorser_description) |>
  relocate(district, .after = endorser_state) |>
  left_join(regions, by = "endorser_state", relationship = "many-to-one") |>
  left_join(home_states, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(
    src_endorser_region = endorser_region,
    endorser_region = region_ref,
    src_home_state_endorsement = home_state_endorsement,
    home_state_endorsement = if_else(endorser_state == home_state,
                                     "TRUE", "FALSE"),
    endorsement_evidence = NA_character_) |>
  relocate(endorsement_evidence, .after = source_row_key)
stopifnot(!anyNA(final$home_state), !anyNA(final$delegate))

cat("\n=== Regions recoded:",
    sum(coalesce(final$endorser_region, "") != final$src_endorser_region),
    "| home-state flags changed:",
    sum(final$home_state_endorsement != final$src_home_state_endorsement),
    "| rows without a region:", sum(is.na(final$endorser_region)), "===\n")

cat("\n=== Names changed:", sum(final$endorser != final$src_endorser_raw),
    "| states filled:", sum(final$filled_state),
    "| descriptions recoded:", sum(final$filled_desc),
    "| districts filled:", sum(!is.na(final$district)), "===\n")

final <- final |>
  select(-standardized_name, -term_state, -term_district, -delegate,
         -filled_state, -filled_desc, -match_method, -region_ref, -home_state)
stopifnot(nrow(final) == nrow(matched))

# ---- 7. Switches -------------------------------------------------------------
exits <- candidates |>
  transmute(contest_id, endorsee = candidate, exit = as.Date(exit_date),
            declared = declared == "TRUE")

ordered <- final |>
  filter(!str_detect(endorser_id, "^U\\d{5}$")) |>
  select(source_row_key, endorser_id, contest_id, endorsee, date) |>
  left_join(exits, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  # A nominee has no exit date and counts as leaving last
  mutate(exit_order = coalesce(exit, as.Date("9999-12-31"))) |>
  group_by(endorser_id, contest_id) |>
  arrange(as.Date(date), exit_order, .by_group = TRUE) |>
  mutate(
    n_endorsements = n(),
    order = row_number(),
    previous = lag(endorsee),
    previous_exit = lag(exit),
    previous_declared = lag(declared),
    # Two rows on the same day for the same candidate cannot be ordered
    tied = as.Date(date) == lag(as.Date(date)) &
      exit_order == lag(exit_order)) |>
  ungroup() |>
  mutate(
    previous_endorsee = if_else(previous == endorsee | coalesce(tied, FALSE),
                                NA_character_, previous),
    switch_type = case_when(
      is.na(previous_endorsee) ~ NA_character_,
      !previous_declared ~ "after_exit",
      !is.na(previous_exit) & as.Date(date) >= previous_exit ~ "after_exit",
      .default = "defection"))
stopifnot(!anyNA(final$date[!str_detect(final$endorser_id, "^U\\d{5}$")]))

final <- final |>
  left_join(select(ordered, source_row_key, previous_endorsee, switch_type),
            by = "source_row_key", relationship = "one-to-one") |>
  relocate(previous_endorsee, switch_type, .after = record_type)

cat("\n=== Switches coded:", sum(!is.na(final$switch_type)),
    "| after_exit:", sum(final$switch_type == "after_exit", na.rm = TRUE),
    "| defection:", sum(final$switch_type == "defection", na.rm = TRUE),
    "===\n")

cat("\n=== Endorsers with more than one endorsement in a contest",
    "(rows in order) ===\n")
ordered |>
  filter(n_endorsements > 1) |>
  left_join(select(final, source_row_key, endorser), by = "source_row_key") |>
  arrange(contest_id, endorser, order) |>
  transmute(contest_id, endorser, order, endorsee, date,
            exit = if_else(declared, as.character(exit), "never ran"),
            previous_endorsee, switch_type) |>
  print(n = Inf, width = Inf)

# ---- Write ------------------------------------------------------------------
write_csv(final, out_path, na = "")
