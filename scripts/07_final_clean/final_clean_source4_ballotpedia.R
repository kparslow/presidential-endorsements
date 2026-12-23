# =============================================================================
# final_clean_source4_ballotpedia.R
#
# Purpose: Final clean of Source 4 (Ballotpedia: the master endorsements
#          table, the 2020 cross-party lists and the 2024 endorsement pages):
#          one row per endorsement, the endorser's standardized name, blanks
#          filled from the officeholder roster, region and home-state flags
#          from the reference tables, and evidence links tidied.
#
# Input:  data/07_matched/source4_ballotpedia_matched.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/candidates.csv
#         data/lookups/reference/state_codes.csv (region)
# Output: data/08_source_final/source4_ballotpedia_final.csv
#
# Steps:
#   1. Duplicates. The same endorsement (same endorser_id, endorsee and
#      contest_id) can appear twice on one 2024 page (src_duplicate_in_page)
#      and again in the master table. One row is kept, chosen by the Source
#      Precedence rule in docs/final_schema.md, applied within the source:
#        a. the most exact date (date_precision: day > month > source > none);
#        b. then the most endorser detail the source gives (endorser_state,
#           district, endorser_description);
#        c. then the 2024 page or 2020 cross-party list before the master
#           table, and the earlier row in the file.
#      The keys of the rows dropped are kept in src_duplicate_rows.
#   2. Roster term. Each row is tied to one roster term of its endorser_id in
#      its endorser_type (non-voting delegates are "us_representative"):
#        - dated row: the term that covers the endorsement date;
#        - officeholder-elect (no term covers the date): the term won, the
#          first one starting after the date;
#        - undated row: the terms overlapping the contest window used at
#          Match (January 1 two years before the contest year to the end of
#          the contest year, narrowed to the endorsee's candidacy), or the
#          whole window when no term overlaps the narrowed one; state and
#          district are taken only where those terms agree.
#   3. Name. endorser becomes the roster's standardized_name; the name as the
#      source writes it moves to src_endorser_raw.
#   4. Blanks filled from the term: endorser_state, district (representatives
#      and delegates only; Ballotpedia gives no districts) and
#      endorser_description. Values the source gives are not changed, except
#      that every roster delegate's description becomes "Delegate to
#      Congress" (Ballotpedia calls some of them "U.S. Representative").
#   5. Added from reference tables (Source 4 gives neither):
#        endorser_region         region of endorser_state in state_codes.csv
#        home_state_endorsement  TRUE when endorser_state is the endorsee's
#                                home_state in candidates.csv
#   6. Evidence links. Several links in one cell, separated by spaces in the
#      source, are separated by "; " as in Source 3; a link starting "www."
#      gets "https://".
#   7. match_method, a working field of the Match stage, is dropped.
#   8. Switches. previous_endorsee and switch_type for each endorsement, from
#      the endorser's rows (same endorser_id, same contest). Row a comes
#      before row r when
#        - both are dated: a's date is earlier; on the same day, a's
#          candidate left the race first (exit_date in candidates.csv; the
#          nominee, with no exit date, leaves last);
#        - either is undated: a's candidate left the race first (the
#          nominee leaves last). The undated rows are Biden in 2024D, the
#          2016 master-table rows, and the primary halves of the 2016 page's
#          two-candidate cells ("Ted Cruz (primary) Donald Trump
#          (general)").
#      When both candidates have the same exit date (or both are nominees)
#      and a row is undated, the order of the two rows is unknown.
#        - previous_endorsee is the candidate of the latest earlier row (the
#          earlier row with no other earlier row after it); NA for the
#          endorser's first endorsement, when the latest earlier rows name
#          more than one candidate, or when they name r's own candidate;
#        - switch_type is "after_exit" when r is dated on or after the
#          previous endorsee's exit_date, when r has a month-only date
#          (date_precision "month") in the month of that exit_date (the
#          first of the month cannot show that r came before the exit;
#          decision 2026-12-23), when r is undated (ordered after
#          the previous endorsee by exit), or when the previous endorsee
#          never entered the race (declared = FALSE in candidates.csv);
#          otherwise "defection". Source 4 has no withdrawals. The 2016
#          page names the earlier candidate of its two-candidate cells
#          (src_switch_candidate); it is kept but not used, and agrees with
#          previous_endorsee except for Labrador, whose page cell names
#          Kasich (the primary row was dropped as a source error at Correct;
#          he endorsed Cruz).
#      Every endorser with more than one endorsement in a contest is printed
#      with the coding, for checking.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")

in_path  <- file.path(dir_matched, "source4_ballotpedia_matched.csv")
out_path <- file.path(dir_source_final, "source4_ballotpedia_final.csv")

dir.create(dir_source_final, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
matched <- read_text(in_path)
stopifnot(nrow(matched) == 2774, !anyDuplicated(matched$source_row_key),
          !anyNA(matched$endorser_id), !anyNA(matched$endorser_type))

roster      <- read_text(file.path(dir_reference, "officeholders.csv"))
candidates  <- read_text(file.path(dir_reference, "candidates.csv"))
state_codes <- read_text(file.path(dir_reference, "state_codes.csv"))

# ---- 1. Duplicates ----------------------------------------------------------
ranked <- matched |>
  mutate(
    precision_rank = match(date_precision, c("day", "month", "source", "none")),
    detail = (!is.na(endorser_state)) + (!is.na(district)) +
      (!is.na(endorser_description)),
    file_rank = if_else(src_file == "bp_master_endorsements", 2L, 1L),
    row_number_in_file = as.integer(str_extract(source_row_key, "\\d+$"))) |>
  group_by(contest_id, endorsee, endorser_id) |>
  arrange(precision_rank, desc(detail), file_rank, row_number_in_file,
          .by_group = TRUE) |>
  mutate(keep = row_number() == 1,
         src_duplicate_rows = if (n() > 1)
           paste(source_row_key[-1], collapse = "; ") else NA_character_) |>
  ungroup()
stopifnot(!anyNA(ranked$precision_rank))

# Duplicates whose dates disagree: the kept date is shown for checking
date_conflicts <- ranked |>
  group_by(contest_id, endorsee, endorser_id) |>
  filter(n_distinct(date, na.rm = TRUE) > 1) |>
  ungroup() |>
  select(source_row_key, endorser, endorsee, date, keep)
if (nrow(date_conflicts) > 0) {
  cat("\n=== Duplicates whose dates disagree (keep = row kept) ===\n")
  print(date_conflicts, n = Inf)
}

deduped <- ranked |>
  filter(keep) |>
  select(-precision_rank, -detail, -file_rank, -row_number_in_file, -keep) |>
  arrange(match(source_row_key, matched$source_row_key))

# ---- 2. Roster term ---------------------------------------------------------
terms <- roster |>
  transmute(endorser_id, endorser_type = office, standardized_name,
            term_state = state, term_district = district,
            delegate = delegate == "TRUE",
            start = as.Date(start_date),
            end = coalesce(as.Date(end_date), as.Date("9999-12-31")))

candidacy <- candidates |>
  transmute(contest_id, endorsee = candidate, entry = as.Date(entry_date),
            exit_next = as.Date(exit_date) + 1)

rows <- deduped |>
  left_join(candidacy, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  transmute(source_row_key, endorser_id, endorser_type,
            test_date = as.Date(date),
            full_start = as.Date(paste0(as.integer(year) - 2, "-01-01")),
            full_end   = as.Date(paste0(as.integer(year) + 1, "-01-01")),
            n_start = pmax(full_start, entry, na.rm = TRUE),
            n_end   = pmin(full_end, exit_next, na.rm = TRUE),
            win_start = if_else(n_start < n_end, n_start, full_start),
            win_end   = if_else(n_start < n_end, n_end, full_end)) |>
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
# Undated rows: terms overlapping the narrowed window; if none does (e.g. an
# endorsement reported before the candidate entered), terms overlapping the
# full contest window. State and district are filled only where every such
# term agrees (a member whose district was renumbered keeps the state but
# gets no district).
undated <- rows |>
  filter(is.na(test_date), start < full_end, end > full_start) |>
  group_by(source_row_key) |>
  mutate(in_narrow = start < win_end & end > win_start) |>
  filter(in_narrow | !any(in_narrow)) |>
  filter(n_distinct(delegate) == 1) |>
  summarise(standardized_name = first(standardized_name),
            term_state = if (n_distinct(term_state) == 1)
              first(term_state) else NA_character_,
            term_district = if (n_distinct(term_district) == 1)
              first(term_district) else NA_character_,
            delegate = first(delegate))

term <- bind_rows(on_date, elect, undated) |>
  select(source_row_key, standardized_name, term_state, term_district,
         delegate)
stopifnot(!anyDuplicated(term$source_row_key))

no_term <- anti_join(deduped, term, by = "source_row_key")
if (nrow(no_term) > 0) {
  cat("\n=== Rows without a single roster term (name kept; no fills) ===\n")
  print(select(no_term, source_row_key, endorser, endorser_id, date),
        n = Inf)
}

# ---- 3-7. Name, blanks, additions, links, working field ---------------------
regions <- state_codes |>
  distinct(state_code, region) |>
  rename(endorser_state = state_code, endorser_region = region)
stopifnot(!anyDuplicated(regions$endorser_state))
home_states <- candidates |>
  transmute(contest_id, endorsee = candidate, home_state)

final <- deduped |>
  left_join(term, by = "source_row_key") |>
  mutate(
    src_endorser_raw = endorser,
    endorser = coalesce(standardized_name, endorser),
    filled_state = is.na(endorser_state) & !is.na(term_state),
    endorser_state = coalesce(endorser_state, term_state),
    district = if_else(endorser_type == "us_representative",
                       coalesce(district, term_district), NA_character_),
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
                                   endorser_description),
    several_links = str_detect(coalesce(endorsement_evidence, ""), "\\s"),
    endorsement_evidence = endorsement_evidence |>
      str_squish() |>
      str_replace_all(" ", "; ") |>
      str_replace_all("(^|; )www\\.", "\\1https://www.")) |>
  relocate(src_endorser_raw, .after = endorser) |>
  left_join(regions, by = "endorser_state", relationship = "many-to-one") |>
  left_join(home_states, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(home_state_endorsement = if_else(endorser_state == home_state,
                                          "TRUE", "FALSE")) |>
  relocate(endorser_region, home_state_endorsement,
           .after = endorsement_evidence) |>
  relocate(src_duplicate_rows, .after = source_row_key)
stopifnot(!anyNA(final$home_state), !anyNA(final$endorser_region),
          !anyNA(final$endorser_state))

cat("\n=== Rows read:", nrow(matched),
    "| duplicate rows dropped:", nrow(matched) - nrow(final),
    "| rows kept:", nrow(final), "===\n")
cat("\n=== Names changed:", sum(final$endorser != final$src_endorser_raw),
    "| states filled:", sum(final$filled_state),
    "| descriptions filled:", sum(final$filled_desc),
    "| delegates relabeled:", sum(final$relabeled_delegate),
    "| districts filled:", sum(!is.na(final$district)), "===\n")
cat("\n=== Cells with several links:", sum(final$several_links),
    "| home-state endorsements:",
    sum(final$home_state_endorsement == "TRUE"), "===\n")

final <- final |>
  select(-standardized_name, -term_state, -term_district, -delegate,
         -filled_state, -filled_desc, -relabeled_delegate, -several_links,
         -match_method, -home_state)
stopifnot(!anyDuplicated(select(final, contest_id, endorsee, endorser_id)))

# ---- 8. Switches ---------------------------------------------------------------
cand <- candidates |>
  transmute(contest_id, endorsee = candidate,
            exit = as.Date(exit_date), declared = declared == "TRUE")

rows_sw <- final |>
  transmute(source_row_key, endorser_id, contest_id, endorsee,
            day = as.Date(date), date_precision) |>
  left_join(cand, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(exit_order = coalesce(exit, as.Date("9999-12-31")))

# TRUE when row x comes before row y (see the header, step 8)
comes_before <- function(day_x, exit_order_x, day_y, exit_order_y) {
  if_else(!is.na(day_x) & !is.na(day_y),
          day_x < day_y | (day_x == day_y & exit_order_x < exit_order_y),
          exit_order_x < exit_order_y)
}

# All pairs of rows by the same endorser in the same contest
pairs <- inner_join(rows_sw, rows_sw, by = c("endorser_id", "contest_id"),
                    suffix = c("_x", "_y"), relationship = "many-to-many") |>
  filter(source_row_key_x != source_row_key_y)

earlier <- pairs |>
  filter(comes_before(day_x, exit_order_x, day_y, exit_order_y))

# Earlier rows (x) that another earlier row (z) comes after
superseded <- earlier |>
  select(source_row_key_y, source_row_key_x, day_x, exit_order_x) |>
  inner_join(earlier |>
               select(source_row_key_y, source_row_key_z = source_row_key_x,
                      day_z = day_x, exit_order_z = exit_order_x),
             by = "source_row_key_y", relationship = "many-to-many") |>
  filter(comes_before(day_x, exit_order_x, day_z, exit_order_z)) |>
  distinct(source_row_key_y, source_row_key_x)

latest <- earlier |>
  anti_join(superseded, by = c("source_row_key_y", "source_row_key_x")) |>
  group_by(source_row_key = source_row_key_y) |>
  summarise(previous = if (n_distinct(endorsee_x) == 1) first(endorsee_x)
                       else NA_character_,
            own = first(endorsee_y), .groups = "drop") |>
  mutate(previous_endorsee = if_else(previous == own, NA_character_,
                                     previous)) |>
  select(source_row_key, previous_endorsee)

coded <- rows_sw |>
  left_join(latest, by = "source_row_key", relationship = "one-to-one") |>
  left_join(select(cand, contest_id, previous_endorsee = endorsee,
                   previous_exit = exit, previous_declared = declared),
            by = c("contest_id", "previous_endorsee"),
            relationship = "many-to-one") |>
  mutate(switch_type = case_when(
    is.na(previous_endorsee) ~ NA_character_,
    !previous_declared ~ "after_exit",
    is.na(day) ~ "after_exit",
    !is.na(previous_exit) & day >= previous_exit ~ "after_exit",
    !is.na(previous_exit) & date_precision == "month" &
      format(day, "%Y-%m") == format(previous_exit, "%Y-%m") ~ "after_exit",
    .default = "defection"))

final <- final |>
  left_join(select(coded, source_row_key, previous_endorsee, switch_type),
            by = "source_row_key", relationship = "one-to-one") |>
  relocate(previous_endorsee, switch_type, .after = record_type)

cat("\n=== Switches coded:", sum(!is.na(final$switch_type)),
    "| after_exit:", sum(final$switch_type == "after_exit", na.rm = TRUE),
    "| defection:", sum(final$switch_type == "defection", na.rm = TRUE),
    "===\n")

# Endorsers with more than one endorsement in a contest whose later rows
# got no previous_endorsee (order unknown)
unordered <- final |>
  group_by(endorser_id, contest_id) |>
  filter(n() > 1, sum(is.na(previous_endorsee)) > 1) |>
  ungroup()
cat("\n=== Endorsers with rows whose order is unknown:",
    n_distinct(paste(unordered$endorser_id, unordered$contest_id)), "===\n")

cat("\n=== Endorsers with more than one endorsement in a contest",
    "(rows in order) ===\n")
final |>
  group_by(endorser_id, contest_id) |>
  filter(n() > 1) |>
  ungroup() |>
  left_join(select(cand, contest_id, endorsee, exit, declared),
            by = c("contest_id", "endorsee"), relationship = "many-to-one") |>
  left_join(select(coded, source_row_key, exit_order),
            by = "source_row_key", relationship = "one-to-one") |>
  arrange(contest_id, endorser, exit_order) |>
  transmute(contest_id, endorser, endorsee, date,
            exit = if_else(declared, as.character(exit), "never ran"),
            previous_endorsee, switch_type) |>
  print(n = Inf, width = Inf)

# ---- Write ------------------------------------------------------------------
write_csv(final, out_path, na = "")
