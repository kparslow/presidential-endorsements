# =============================================================================
# final_clean_source5_hand_collected.R
#
# Purpose: Final clean of Source 5: endorsements missing from Sources 1-4,
#          entered by hand with their evidence.
#
# Input:  data/03_reviewed/hand_collected/hand_collected_endorsements.csv
#           (entered by hand; one row per endorsement)
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/state_codes.csv (region)
#         data/lookups/reference/candidates.csv (home_state)
# Output: data/08_source_final/source5_hand_collected_final.csv
#
# The rows are entered in the schema's formats, with the endorser's roster ID,
# so the standardize, scope, correct and match stages are not needed. This
# script does their checks instead: each endorser must hold a version 1 office
# on the endorsement date, and each row must have evidence and either an exact
# date (date_precision "day") or the date of the article cited ("source").
# The endorser's name, office, description, party, state and district are
# entered by hand and checked against the roster term on the date; the script
# stops if one differs or is blank where the roster has a value. The weight
# entered is checked at the merged final clean, which assigns the final weight
# and records a different entered weight in notes. Details of the evidence
# (evidence_type, evidence_title, evidence_date, evidence_other) and
# entry_note are kept in src_ columns.
# Switches are coded at the merge, from all the sources' rows.
# =============================================================================

library(readr)
library(dplyr)

source("scripts/functions/paths.R")

in_path  <- file.path(dir_reviewed, "hand_collected",
                      "hand_collected_endorsements.csv")
out_path <- file.path(dir_source_final, "source5_hand_collected_final.csv")

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

entered    <- read_text(in_path)
roster     <- read_text(file.path(dir_reference, "officeholders.csv"))
states     <- read_text(file.path(dir_reference, "state_codes.csv"))
candidates <- read_text(file.path(dir_reference, "candidates.csv"))

# ---- Checks on the entries --------------------------------------------------
stopifnot(
  !anyNA(select(entered, row_id, contest_id, endorsee, endorser, endorser_id,
                endorser_type, endorser_description, endorser_party,
                endorser_state, weight, date, date_precision, record_type,
                endorsement_evidence)),
  !anyDuplicated(entered$row_id),
  all(entered$date_precision %in% c("day", "source")),
  all(entered$record_type %in% c("endorsement", "withdrawal")),
  # Dates must be YYYY-MM-DD (Excel can change them to M/D/YY when it saves)
  all(grepl("^\\d{4}-\\d{2}-\\d{2}$", entered$date)),
  !anyNA(as.Date(entered$date, format = "%Y-%m-%d")))

# ---- Roster term on the endorsement date ------------------------------------
terms <- roster |>
  transmute(endorser_id, start_date,
            end_date = coalesce(end_date, "9999-12-31"),
            roster_endorser = standardized_name,
            roster_endorser_type = office,
            roster_endorser_description = case_when(
              office == "governor"   ~ "Governor",
              office == "us_senator" ~ "U.S. Senator",
              delegate == "TRUE"     ~ "Delegate to Congress",
              .default               = "U.S. Representative"),
            roster_endorser_party = party,
            roster_endorser_state = state,
            roster_district = district)

in_office <- entered |>
  inner_join(terms, by = "endorser_id", relationship = "many-to-many") |>
  filter(start_date <= date, date < end_date)

# Exactly one term per row
not_one_term <- entered |>
  filter(!row_id %in% in_office$row_id |
           row_id %in% in_office$row_id[duplicated(in_office$row_id)])
if (nrow(not_one_term) > 0) {
  print(select(not_one_term, row_id, endorser, endorser_id, date))
  stop("Rows with no single roster term on the date (above)")
}

# Entered values against the roster's (blank and "" count as the same)
checked <- c("endorser", "endorser_type", "endorser_description",
             "endorser_party", "endorser_state", "district")
differs <- bind_rows(lapply(checked, function(col) {
  tibble(row_id = in_office$row_id, column = col,
         entered = in_office[[col]],
         roster = in_office[[paste0("roster_", col)]]) |>
    filter(coalesce(entered, "") != coalesce(roster, ""))
}))
if (nrow(differs) > 0) {
  print(differs, n = Inf)
  stop("Entered values that differ from the roster (above)")
}

# ---- Fields from the reference tables ---------------------------------------
regions <- distinct(states, endorser_state = state_code,
                    endorser_region = region)

final <- in_office |>
  left_join(regions, by = "endorser_state", relationship = "many-to-one") |>
  left_join(select(candidates, contest_id, endorsee = candidate, home_state),
            by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(
    year = substr(contest_id, 1, 4),
    party = substr(contest_id, 5, 5),
    date_raw = coalesce(date_raw, date),
    source_dataset = "Hand-collected",
    source_row_key = paste0("hand_collected:", row_id),
    home_state_endorsement = as.character(endorser_state == home_state))
stopifnot(!anyNA(final$endorser_region), !anyNA(final$home_state))

final <- final |>
  select(contest_id, year, party, endorsee, endorser, endorser_id,
         endorser_type, endorser_description, endorser_state, district,
         date, date_precision, date_raw, weight, record_type, source_dataset,
         source_row_key, endorsement_evidence, endorser_region,
         home_state_endorsement, src_endorser_party = endorser_party,
         src_evidence_type = evidence_type,
         src_evidence_title = evidence_title,
         src_evidence_date = evidence_date,
         src_evidence_other = evidence_other, src_entry_note = entry_note)

# ---- Write ------------------------------------------------------------------
write_csv(final, out_path, na = "")
cat("\n=== Hand-collected rows:", nrow(final), "| written:", out_path,
    "===\n")
print(select(final, contest_id, endorser, endorser_type, endorser_state,
             endorsee, date))
