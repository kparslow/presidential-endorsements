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
#      changed (Source 2 gives every state and description), except that
#      every roster delegate's description becomes "Delegate to Congress"
#      (Source 2 calls them "U.S. Representative").
#   4. Added from reference tables (Source 2 gives neither):
#        endorser_region         region of endorser_state in state_codes.csv
#        home_state_endorsement  TRUE when endorser_state is the endorsee's
#                                home_state in candidates.csv
#   5. match_method, a working field of the Match stage, is dropped.
#   6. Withdrawals (rows with count = -1). A withdrawal dated the same day as
#      the same endorser's endorsement of another candidate records a switch:
#      the switch is coded on that endorsement (step 7) and the withdrawal
#      row is dropped. A withdrawal dated on or after the candidate's exit
#      (a lapse) is dropped. Any other withdrawal is kept as a reported
#      withdrawal (Johanns-Quayle, fivethirtyeight:1377).
#   6b. Repeated endorsements. Where the same endorser endorses the same
#      candidate twice in a contest (O'Brien and Cellucci, each once copied
#      from Source 1 and once reported later), the earlier row is kept and
#      the later row is dropped, its key kept in src_duplicate_rows.
#   7. Switches. previous_endorsee and switch_type for each endorsement, from
#      the endorser's endorsements (same endorser_id, same contest) in order:
#        - row a comes before row r when a's date is earlier; on the same
#          day, when a's candidate left the race first (exit_date in
#          candidates.csv; the nominee, with no exit date, leaves last);
#        - previous_endorsee is the candidate of the latest earlier row, NA
#          for the endorser's first endorsement or when the latest earlier
#          row names r's own candidate;
#        - switch_type is "after_withdrawal" when a kept withdrawal of the
#          previous endorsee by the same endorser falls between the two
#          endorsements; otherwise "after_exit" when r is dated on or after
#          the previous endorsee's exit_date, or the previous endorsee never
#          entered the race (declared = FALSE in candidates.csv); otherwise
#          "defection".
#      Unattributed endorsers (U#####) are each a different person and get
#      no switches. The script checks that each dropped switch withdrawal
#      names the candidate coded as previous_endorsee on the same day, and
#      writes every endorser with more than one endorsement in a contest,
#      with the coding, to data/scratch/switches_source2_fivethirtyeight.csv
#      (gitignored) for checking.
#   8. List dates. Rows dated 2008-07-10 whose evidence is The Hill's 2008 list
#      of endorsements carry the day the page was archived, not the day of
#      the endorsement, so their date_precision becomes "source" (decision
#      2026-12-28). At the merge, a row from another source with an exact
#      date is then kept over them.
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
stopifnot(nrow(matched) == 3405, !anyDuplicated(matched$source_row_key),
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
      .default                      = "U.S. Representative")),
    relabeled_delegate = delegate %in% TRUE &
      endorser_description != "Delegate to Congress",
    endorser_description = if_else(delegate %in% TRUE,
                                   "Delegate to Congress",
                                   endorser_description)) |>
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
    "| delegates relabeled:", sum(final$relabeled_delegate),
    "| districts filled:", sum(!is.na(final$district)), "===\n")

final <- final |>
  select(-standardized_name, -term_state, -term_district, -delegate,
         -filled_state, -filled_desc, -relabeled_delegate, -match_method,
         -home_state)
stopifnot(nrow(final) == nrow(matched))

# ---- 6. Withdrawals ------------------------------------------------------------
exits <- candidates |>
  transmute(contest_id, endorsee = candidate, exit = as.Date(exit_date),
            declared = declared == "TRUE")

withdrawals <- final |>
  filter(record_type == "withdrawal") |>
  select(source_row_key, endorser, endorser_id, contest_id, endorsee, date) |>
  left_join(select(exits, contest_id, endorsee, exit),
            by = c("contest_id", "endorsee"), relationship = "many-to-one")

# Same-day endorsements of another candidate by the same endorser
switch_records <- withdrawals |>
  inner_join(final |>
               filter(record_type == "endorsement") |>
               select(endorser_id, contest_id, date,
                      new_row = source_row_key, new_endorsee = endorsee),
             by = c("endorser_id", "contest_id", "date"),
             relationship = "many-to-many") |>
  filter(new_endorsee != endorsee)

lapses <- withdrawals |>
  filter(!source_row_key %in% switch_records$source_row_key,
         !is.na(exit), as.Date(date) >= exit)
kept_withdrawals <- withdrawals |>
  filter(!source_row_key %in% c(switch_records$source_row_key,
                                lapses$source_row_key))

final <- final |>
  filter(!source_row_key %in% c(switch_records$source_row_key,
                                lapses$source_row_key))

cat("\n=== Withdrawals:", nrow(withdrawals),
    "| switch records dropped:", n_distinct(switch_records$source_row_key),
    "| lapses dropped:", nrow(lapses),
    "| kept:", nrow(kept_withdrawals), "===\n")
cat("\n=== Withdrawals dropped as lapses and withdrawals kept ===\n")
bind_rows(mutate(lapses, handling = "lapse, dropped"),
          mutate(kept_withdrawals, handling = "kept")) |>
  transmute(source_row_key, contest_id, endorser, endorsee, date,
            exit = as.character(exit), handling) |>
  print(n = Inf, width = Inf)

# ---- 6b. Repeated endorsements -------------------------------------------------
# The same endorser endorsing the same candidate twice in one contest: keep
# the earlier row (then the earlier row in the file)
repeats <- final |>
  filter(record_type == "endorsement",
         !str_detect(endorser_id, "^U\\d{5}$")) |>
  mutate(row_number_in_file = as.integer(str_extract(source_row_key,
                                                     "\\d+$"))) |>
  group_by(endorser_id, contest_id, endorsee) |>
  filter(n() > 1) |>
  arrange(as.Date(date), row_number_in_file, .by_group = TRUE) |>
  mutate(keep = row_number() == 1,
         src_duplicate_rows = paste(source_row_key[-1], collapse = "; ")) |>
  ungroup()

cat("\n=== Repeated endorsements dropped:", sum(!repeats$keep), "===\n")
repeats |>
  transmute(source_row_key, endorser, endorsee, date,
            evidence = str_trunc(endorsement_evidence, 40),
            handling = if_else(keep, "kept", "dropped")) |>
  print(n = Inf, width = Inf)

final <- final |>
  filter(!source_row_key %in% repeats$source_row_key[!repeats$keep]) |>
  left_join(filter(repeats, keep) |> select(source_row_key, src_duplicate_rows),
            by = "source_row_key", relationship = "one-to-one") |>
  relocate(src_duplicate_rows, .after = source_row_key)

# ---- 7. Switches ---------------------------------------------------------------
ordered <- final |>
  filter(record_type == "endorsement",
         !str_detect(endorser_id, "^U\\d{5}$")) |>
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
    previous_date = lag(date),
    previous_exit = lag(exit),
    previous_declared = lag(declared),
    # Two rows on the same day for the same candidate cannot be ordered
    tied = as.Date(date) == lag(as.Date(date)) &
      exit_order == lag(exit_order)) |>
  ungroup() |>
  mutate(previous_endorsee = if_else(previous == endorsee |
                                       coalesce(tied, FALSE),
                                     NA_character_, previous))
stopifnot(!anyNA(ordered$date))

# A kept withdrawal of the previous endorsee between the two endorsements
after_withdrawal <- ordered |>
  filter(!is.na(previous_endorsee)) |>
  inner_join(select(kept_withdrawals, endorser_id, contest_id,
                    previous_endorsee = endorsee, w_date = date),
             by = c("endorser_id", "contest_id", "previous_endorsee"),
             relationship = "many-to-many") |>
  filter(w_date >= previous_date, w_date <= date) |>
  distinct(source_row_key)

ordered <- ordered |>
  mutate(switch_type = case_when(
    is.na(previous_endorsee) ~ NA_character_,
    source_row_key %in% after_withdrawal$source_row_key ~ "after_withdrawal",
    !previous_declared ~ "after_exit",
    !is.na(previous_exit) & as.Date(date) >= previous_exit ~ "after_exit",
    .default = "defection"))

final <- final |>
  left_join(select(ordered, source_row_key, previous_endorsee, switch_type),
            by = "source_row_key", relationship = "one-to-one") |>
  relocate(previous_endorsee, switch_type, .after = record_type)

cat("\n=== Switches coded:", sum(!is.na(final$switch_type)),
    "| after_exit:", sum(final$switch_type == "after_exit", na.rm = TRUE),
    "| defection:", sum(final$switch_type == "defection", na.rm = TRUE),
    "| after_withdrawal:",
    sum(final$switch_type == "after_withdrawal", na.rm = TRUE), "===\n")

# Each dropped switch withdrawal should name the candidate coded as the
# same-day endorsement's previous_endorsee
switch_check <- switch_records |>
  left_join(select(ordered, new_row = source_row_key, previous_endorsee),
            by = "new_row", relationship = "many-to-one") |>
  filter(is.na(previous_endorsee) | previous_endorsee != endorsee)
cat("\n=== Switch withdrawals not matching the coded previous_endorsee:",
    nrow(switch_check), "===\n")
if (nrow(switch_check) > 0) {
  print(select(switch_check, source_row_key, endorser, date,
               withdrawn = endorsee, new_endorsee, previous_endorsee),
        n = Inf, width = Inf)
}

# Endorsers with more than one endorsement in a contest, rows in order, for
# checking in Excel (data/scratch/ is gitignored, as the data are private)
switch_list <- ordered |>
  filter(n_endorsements > 1) |>
  left_join(select(final, source_row_key, endorser), by = "source_row_key") |>
  arrange(contest_id, endorser, order) |>
  transmute(contest_id, endorser, order, endorsee, date,
            exit = if_else(declared, as.character(exit), "never ran"),
            previous_endorsee, switch_type, source_row_key)
switch_list_path <- "data/scratch/switches_source2_fivethirtyeight.csv"
dir.create(dirname(switch_list_path), showWarnings = FALSE)
write_csv(switch_list, switch_list_path, na = "")
cat("\n=== Endorsers with more than one endorsement in a contest:",
    n_distinct(paste(switch_list$endorser, switch_list$contest_id)),
    "endorser-contests,", nrow(switch_list), "rows, written to",
    switch_list_path, "===\n")

# ---- 8. List dates ----------------------------------------------------------
hill_list <- final$date %in% "2008-07-10" &
  str_detect(coalesce(final$endorsement_evidence, ""),
             fixed("thehill.com/endorsements-2008"))
stopifnot(all(final$date_precision[hill_list] == "day"))
final <- final |>
  mutate(date_precision = if_else(hill_list, "source", date_precision))
cat("\n=== Rows dated from The Hill's 2008 list (now \"source\"):",
    sum(hill_list), "===\n")

# ---- Write ------------------------------------------------------------------
write_csv(final, out_path, na = "")
