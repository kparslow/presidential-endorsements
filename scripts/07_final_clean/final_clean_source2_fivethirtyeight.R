# =============================================================================
# final_clean_source2_fivethirtyeight.R
#
# Purpose: Final clean of Source 2 (FiveThirtyEight endorsement data, shared
#          by Nathaniel Rakich): the matched rows with the endorser's
#          standardized name, a district from the officeholder roster, and
#          region and home-state flags from the reference tables.
#
# The input and output are gitignored (the raw file was shared privately);
# the script stops if the matched file is absent.
#
# Input:  data/07_matched/source2_fivethirtyeight_matched.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/unattributed_endorsers.csv
#         data/lookups/reference/candidates.csv
#         data/lookups/reference/state_codes.csv (region)
# Output: data/08_source_final/source2_fivethirtyeight_final.csv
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
#   3. Blanks filled from the term: endorser_state, district (representatives
#      only; Source 2 gives no districts) and endorser_description
#      ("Governor", "U.S. Senator", "U.S. Representative", or "Delegate to
#      Congress" for non-voting delegates). Values the source gives are not
#      changed (Source 2 gives every state and description).
#   4. Added from reference tables (Source 2 gives neither):
#        endorser_region         region of endorser_state in state_codes.csv
#        home_state_endorsement  TRUE when endorser_state is the endorsee's
#                                home_state in candidates.csv
#   5. All 400 withdrawal rows are kept. They are classified after the
#      sources are merged (docs/final_schema.md, Withdrawals and switches).
#   6. match_method, a working field of the Match stage, is dropped.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")

in_path  <- file.path(dir_matched, "source2_fivethirtyeight_matched.csv")
out_path <- file.path(dir_source_final, "source2_fivethirtyeight_final.csv")

if (!file.exists(in_path)) {
  stop("Source 2 matched file not found: ", in_path,
       " (FiveThirtyEight data is not in the repository)")
}

dir.create(dir_source_final, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
matched <- read_text(in_path)
stopifnot(nrow(matched) == 3400, !anyDuplicated(matched$source_row_key),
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
  rename(endorser_state = state_code, endorser_region = region)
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
    filled_desc = is.na(endorser_description),
    endorser_description = coalesce(endorser_description, case_when(
      endorser_type == "governor"   ~ "Governor",
      endorser_type == "us_senator" ~ "U.S. Senator",
      delegate                      ~ "Delegate to Congress",
      .default                      = "U.S. Representative"))) |>
  relocate(src_endorser_raw, .after = endorser) |>
  relocate(district, .after = endorser_state) |>
  left_join(regions, by = "endorser_state", relationship = "many-to-one") |>
  left_join(home_states, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(home_state_endorsement = if_else(endorser_state == home_state,
                                          "TRUE", "FALSE")) |>
  relocate(endorser_region, home_state_endorsement, .after = count)
stopifnot(!anyNA(final$home_state), !anyNA(final$endorser_region))

cat("\n=== Records:", sum(final$record_type == "endorsement"),
    "endorsements and", sum(final$record_type == "withdrawal"),
    "withdrawals | home-state endorsements:",
    sum(final$home_state_endorsement == "TRUE" &
          final$record_type == "endorsement"), "===\n")

cat("\n=== Names changed:", sum(final$endorser != final$src_endorser_raw),
    "| states filled:", sum(final$filled_state),
    "| descriptions filled:", sum(final$filled_desc),
    "| districts filled:", sum(!is.na(final$district)), "===\n")

final <- final |>
  select(-standardized_name, -term_state, -term_district, -delegate,
         -filled_state, -filled_desc, -match_method, -home_state)
stopifnot(nrow(final) == nrow(matched))

# ---- Write ------------------------------------------------------------------
write_csv(final, out_path, na = "")
