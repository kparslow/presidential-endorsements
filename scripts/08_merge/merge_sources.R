# =============================================================================
# merge_sources.R
#
# Purpose: Merge the five sources' final files into one row per endorsement
#          (or withdrawal), keeping one row where sources overlap.
#
# Input:  data/08_source_final/source1_party_decides_final.csv
#         data/08_source_final/source2_fivethirtyeight_final.csv (gitignored)
#         data/08_source_final/source3_dia_final.csv
#         data/08_source_final/source4_ballotpedia_final.csv
#         data/08_source_final/source5_hand_collected_final.csv
#         data/lookups/crosswalks/merge_date_review.csv (decisions; Excel)
#         data/lookups/crosswalks/merge_notes.csv (source footnotes)
#         data/lookups/reference/candidates.csv
# Output: data/09_merged/merged_endorsements.csv
#         data/lookups/crosswalks/merge_date_review.csv (rewritten with the
#         current date conflicts; decisions already made are kept)
#
# Steps:
#   1. Read the five files, keeping the core and supplementary fields; src_
#      columns stay in data/08_source_final/ (later steps join back by
#      source_row_key when they need one).
#   2. Overlaps. Rows with the same endorser_id, endorsee, contest_id and
#      record_type are one endorsement, unless the same endorser has an
#      endorsement of another candidate (in any source) dated between them:
#      then they are separate endorsements (Blackburn: Romney 2007-01-05,
#      Thompson 2007-05-25, Romney again 2008-01-28). Undated rows stay with
#      the latest dated endorsement of the candidate. One row is kept by the
#      Source
#      Precedence rule (docs/final_schema.md): the most exact date
#      (date_precision day > month > source > none), then the most endorser
#      detail (endorser_state, district, endorser_description), then source
#      order (1, 2, 3, 4, 5).
#   3. Date conflicts. Overlaps whose sources give different dates are
#      listed in merge_date_review.csv. A month-only date (date_precision
#      "month", coded as the 1st) agrees with any date in the same month,
#      so it is not a conflict (Ballotpedia's "June 2015" and Democracy in
#      Action's 2015-06-12; decision 2026-12-23). Conflicts are listed one
#      line each, with every source's
#      date and evidence and the row the rule keeps. A source number in
#      keep_source (1-5) keeps that source's row instead; blank keeps the
#      rule's row. The file is rewritten on every run with the current
#      conflicts; decisions are carried over by endorser_id, contest_id and
#      endorsee, and decisions for overlaps that no longer conflict are
#      printed.
#   4. also_in_sources: the other sources listing the endorsement, in source
#      order, separated by "; ".
#   5. Blank fields of the kept row filled from the other rows, in source
#      order: endorsement_evidence, weight, endorser_ideology,
#      ideological_distance. The kept row's own values are not replaced.
#   5b. notes: details the merged row does not otherwise keep, separated by
#      " | ": first any source footnote for the endorsement from
#      merge_notes.csv (source_row_key of a row of the endorsement in any
#      source, note), then, for each row dropped as a duplicate, its date
#      and evidence link where they differ from the kept row's (an undated
#      dropped row adds no date, nor does a month-only date in the kept
#      date's month, or any date in a month-only kept date's month), as "<source> (<source_row_key>): date ...;
#      evidence ...". Dropped rows that add nothing are recorded only in
#      also_in_sources.
#   6. Switches in the merged file. Each endorser's rows in the merged file
#      (same endorser_id, same contest) are ordered as at final clean (by
#      date; on the same day, or when a row is undated, the candidate who
#      left the race first comes first); previous_endorsee is the candidate
#      of the latest earlier row, and switch_type follows the final-clean
#      rules ("after_withdrawal" when a withdrawal of the previous endorsee
#      falls between the two endorsements, then "after_exit", including a
#      month-only date in the month of the previous endorsee's exit, then
#      "defection"). The merged order, which draws on all five sources,
#      replaces a source's coding where they differ (Johanns: a withdrawal
#      from Source 2 on a row kept from Source 1; Blackburn: a second Romney
#      endorsement from Source 3 before a McCain row kept from Source 2) and
#      fills endorsements a source left without one (switches split across
#      sources). Where the merged order cannot place a row, the source's
#      coding is kept. Added and changed switches are printed.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)
library(tidyr)

source("scripts/functions/paths.R")

files <- c(
  `1` = file.path(dir_source_final, "source1_party_decides_final.csv"),
  `2` = file.path(dir_source_final, "source2_fivethirtyeight_final.csv"),
  `3` = file.path(dir_source_final, "source3_dia_final.csv"),
  `4` = file.path(dir_source_final, "source4_ballotpedia_final.csv"),
  `5` = file.path(dir_source_final, "source5_hand_collected_final.csv"))
review_path <- file.path(dir_crosswalk, "merge_date_review.csv")
out_path    <- file.path(dir_merged, "merged_endorsements.csv")

missing_files <- files[!file.exists(files)]
if (length(missing_files) > 0) {
  stop("Source final file(s) not found: ",
       paste(missing_files, collapse = ", "),
       " (run the scripts in scripts/07_final_clean/ first)")
}
dir.create(dir_merged, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- 1. Read ----------------------------------------------------------------
fields <- c("contest_id", "year", "party", "endorsee", "endorser",
            "endorser_id", "endorser_type", "endorser_description",
            "endorser_state", "district", "date", "date_precision",
            "date_raw", "weight", "record_type", "previous_endorsee",
            "switch_type", "source_dataset", "source_row_key",
            "endorsement_evidence", "count", "endorser_region",
            "endorser_ideology", "ideological_distance",
            "home_state_endorsement")

all_rows <- bind_rows(lapply(names(files), function(n) {
  read_text(files[[n]]) |>
    select(any_of(fields)) |>
    mutate(source_number = as.integer(n))
}))
stopifnot(!anyDuplicated(all_rows$source_row_key),
          !anyNA(all_rows$endorser_id))

cat("\n=== Rows read by source:",
    paste(names(table(all_rows$source_number)), table(all_rows$source_number),
          sep = ": ", collapse = " | "), "===\n")

source_names <- all_rows |>
  distinct(source_number, source_dataset) |>
  arrange(source_number)
stopifnot(!anyDuplicated(source_names$source_number))

# ---- 2. Overlaps: rule ------------------------------------------------------
# Endorsements of another candidate by the same endorser, from any source
other_dates <- all_rows |>
  filter(record_type == "endorsement", !is.na(date)) |>
  distinct(endorser_id, contest_id, other = endorsee,
           other_day = as.Date(date))

# Rows of one endorser, candidate and contest start a new endorsement (event)
# when another candidate's endorsement falls between them and the previous
# dated row
breaks <- all_rows |>
  filter(!is.na(date)) |>
  distinct(endorser_id, contest_id, endorsee, record_type,
           day = as.Date(date)) |>
  group_by(endorser_id, contest_id, endorsee, record_type) |>
  arrange(day, .by_group = TRUE) |>
  mutate(previous_day = lag(day)) |>
  ungroup() |>
  left_join(other_dates, by = c("endorser_id", "contest_id"),
            relationship = "many-to-many") |>
  group_by(endorser_id, contest_id, endorsee, record_type, day) |>
  summarise(new_event = any(record_type == "endorsement" &
                              other != endorsee & other_day > previous_day &
                              other_day < day, na.rm = TRUE),
            .groups = "drop") |>
  group_by(endorser_id, contest_id, endorsee, record_type) |>
  arrange(day, .by_group = TRUE) |>
  mutate(event = 1L + cumsum(new_event)) |>
  ungroup() |>
  select(-new_event)

all_rows <- all_rows |>
  left_join(breaks |> mutate(date = as.character(day)) |> select(-day),
            by = c("endorser_id", "contest_id", "endorsee", "record_type",
                   "date"),
            relationship = "many-to-one") |>
  group_by(endorser_id, contest_id, endorsee, record_type) |>
  mutate(event = coalesce(event, max(c(event, 1L), na.rm = TRUE))) |>
  ungroup()

split_rows <- all_rows |>
  group_by(endorser_id, contest_id, endorsee, record_type) |>
  filter(n_distinct(event) > 1) |>
  ungroup()
cat("\n=== Endorsements kept apart (another candidate endorsed in between):",
    n_distinct(paste(split_rows$endorser_id, split_rows$contest_id,
                     split_rows$endorsee)), "===\n")
if (nrow(split_rows) > 0) {
  split_rows |>
    transmute(contest_id, endorser, endorsee, date, event, source_dataset) |>
    arrange(contest_id, endorser, date) |>
    print(n = Inf, width = Inf)
}

key_cols <- c("endorser_id", "contest_id", "endorsee", "record_type", "event")

ranked <- all_rows |>
  mutate(precision_rank = match(date_precision,
                                c("day", "month", "source", "none")),
         detail = (!is.na(endorser_state)) + (!is.na(district)) +
           (!is.na(endorser_description))) |>
  group_by(across(all_of(key_cols))) |>
  arrange(precision_rank, desc(detail), source_number, .by_group = TRUE) |>
  mutate(rule_keep = row_number() == 1,
         n_sources = n_distinct(source_number)) |>
  ungroup()
stopifnot(!anyNA(ranked$precision_rank))

# Within a source each endorsement appears once (settled at final clean)
stopifnot(!anyDuplicated(select(ranked, all_of(key_cols), source_number)))

# ---- 3. Date conflicts and review decisions ---------------------------------
# TRUE when two of the dates disagree. A month-only date agrees with any
# date in its month (see the header, step 3).
dates_disagree <- function(date, precision) {
  keep <- !is.na(date)
  d <- date[keep]; p <- precision[keep]
  if (n_distinct(d) < 2) return(FALSE)
  pairs <- combn(length(d), 2)
  i <- pairs[1, ]; j <- pairs[2, ]
  any(d[i] != d[j] &
        !((p[i] == "month" | p[j] == "month") &
            substr(d[i], 1, 7) == substr(d[j], 1, 7)))
}

conflicts <- ranked |>
  group_by(across(all_of(key_cols))) |>
  filter(dates_disagree(date, date_precision)) |>
  ungroup()

review_lines <- conflicts |>
  group_by(endorser_id, contest_id, endorsee, event) |>
  summarise(endorser = first(endorser),
            rule_source = source_number[rule_keep],
            rule_date = date[rule_keep],
            .groups = "drop") |>
  left_join(conflicts |>
              select(endorser_id, contest_id, endorsee, event, source_number,
                     date, endorsement_evidence, source_row_key) |>
              pivot_wider(names_from = source_number,
                          values_from = c(date, endorsement_evidence,
                                          source_row_key),
                          names_glue = "{.value}_s{source_number}"),
            by = c("endorser_id", "contest_id", "endorsee", "event"))
stopifnot(!anyDuplicated(select(review_lines, endorser_id, contest_id,
                                endorsee)))
for (col in paste0(rep(c("date", "endorsement_evidence", "source_row_key"),
                       each = 5), "_s", 1:5)) {
  if (!col %in% names(review_lines)) review_lines[[col]] <- NA_character_
}

decisions <- if (file.exists(review_path)) {
  read_text(review_path) |>
    select(endorser_id, contest_id, endorsee, keep_source, note)
} else {
  tibble(endorser_id = character(), contest_id = character(),
         endorsee = character(), keep_source = character(),
         note = character())
}

stale <- anti_join(filter(decisions, !is.na(keep_source) | !is.na(note)),
                   review_lines,
                   by = c("endorser_id", "contest_id", "endorsee"))
if (nrow(stale) > 0) {
  cat("\n=== Review decisions for overlaps that no longer conflict",
      "(not applied; removed from the review file) ===\n")
  print(stale, n = Inf, width = Inf)
}

review_out <- review_lines |>
  left_join(decisions, by = c("endorser_id", "contest_id", "endorsee"),
            relationship = "one-to-one") |>
  arrange(contest_id, endorser, endorsee) |>
  select(-event) |>
  select(contest_id, endorser, endorsee, endorser_id, rule_source,
         rule_date, keep_source, note,
         date_s1, date_s2, date_s3, date_s4, date_s5,
         endorsement_evidence_s1, endorsement_evidence_s2,
         endorsement_evidence_s3, endorsement_evidence_s4,
         endorsement_evidence_s5,
         source_row_key_s1, source_row_key_s2, source_row_key_s3,
         source_row_key_s4, source_row_key_s5)
# Byte-order mark so Excel reads the file as UTF-8 (e.g. "Raúl Grijalva")
write_excel_csv(review_out, review_path, na = "")

decided <- review_out |>
  filter(!is.na(keep_source)) |>
  transmute(endorser_id, contest_id, endorsee,
            keep_source = as.integer(keep_source)) |>
  inner_join(distinct(review_lines, endorser_id, contest_id, endorsee, event),
             by = c("endorser_id", "contest_id", "endorsee"))
stopifnot(!anyNA(decided$keep_source), all(decided$keep_source %in% 1:5))

cat("\n=== Date conflicts:", nrow(review_out),
    "| decided in the review file:", nrow(decided),
    "| kept by the rule:", nrow(review_out) - nrow(decided),
    "| file:", review_path, "===\n")

# A decision must name a source that lists the endorsement
ranked <- ranked |>
  left_join(decided, by = c("endorser_id", "contest_id", "endorsee",
                            "event"),
            relationship = "many-to-one") |>
  group_by(across(all_of(key_cols))) |>
  mutate(keep = if (!is.na(first(keep_source)))
                  source_number == first(keep_source) else rule_keep) |>
  ungroup()
bad_decisions <- ranked |>
  group_by(across(all_of(key_cols))) |>
  filter(sum(keep) != 1) |>
  ungroup()
if (nrow(bad_decisions) > 0) {
  print(distinct(bad_decisions, endorser, contest_id, endorsee, keep_source))
  stop("keep_source names a source that does not list the endorsement")
}
ranked <- ranked |> select(-keep_source)

# ---- 4-5. One row per endorsement, other sources, blank fields --------------
fill_cols <- c("endorsement_evidence", "weight", "endorser_ideology",
               "ideological_distance")

others <- ranked |>
  arrange(source_number) |>
  group_by(across(all_of(key_cols))) |>
  summarise(
    also_in_sources = if (sum(!keep) > 0)
      paste(source_dataset[!keep], collapse = "; ") else NA_character_,
    across(all_of(fill_cols), ~ first(na.omit(.x)), .names = "any_{.col}"),
    .groups = "drop")

merged <- ranked |>
  filter(keep) |>
  left_join(others, by = key_cols, relationship = "one-to-one") |>
  mutate(evidence_filled = is.na(endorsement_evidence) &
           !is.na(any_endorsement_evidence),
         endorsement_evidence = coalesce(endorsement_evidence,
                                         any_endorsement_evidence),
         weight = coalesce(weight, any_weight),
         endorser_ideology = coalesce(endorser_ideology,
                                      any_endorser_ideology),
         ideological_distance = coalesce(ideological_distance,
                                         any_ideological_distance)) |>
  select(-starts_with("any_"))

cat("\n=== Merged rows:", nrow(merged),
    "| in one source:", sum(merged$n_sources == 1),
    "| in two:", sum(merged$n_sources == 2),
    "| in three:", sum(merged$n_sources == 3),
    "| in four:", sum(merged$n_sources == 4), "===\n")
cat("\n=== Kept rows by source:",
    paste(names(table(merged$source_number)), table(merged$source_number),
          sep = ": ", collapse = " | "),
    "| evidence filled from another source:", sum(merged$evidence_filled),
    "===\n")

# ---- 5b. Notes --------------------------------------------------------------
# Dropped rows: only the date and evidence that differ from the kept row
kept_values <- merged |>
  select(all_of(key_cols), kept_date = date, kept_precision = date_precision,
         kept_evidence = endorsement_evidence)

dropped_notes <- ranked |>
  filter(!keep) |>
  inner_join(kept_values, by = key_cols, relationship = "many-to-one") |>
  mutate(same_month = !is.na(kept_date) & !is.na(date) &
           substr(date, 1, 7) == substr(kept_date, 1, 7) &
           (date_precision == "month" | kept_precision == "month"),
         other_date = !is.na(date) & date != coalesce(kept_date, "") &
           !same_month,
         other_evidence = !is.na(endorsement_evidence) &
           endorsement_evidence != coalesce(kept_evidence, "")) |>
  filter(other_date | other_evidence) |>
  mutate(note = paste0(
    source_dataset, " (", source_row_key, "): ",
    case_when(
      other_date & other_evidence ~
        paste0("date ", date, "; evidence ", endorsement_evidence),
      other_date ~ paste0("date ", date),
      .default = paste0("evidence ", endorsement_evidence)))) |>
  arrange(source_number) |>
  group_by(across(all_of(key_cols))) |>
  summarise(dropped_note = paste(note, collapse = " | "), .groups = "drop")

# Source footnotes, attached to the endorsement whatever row is kept
footnotes <- read_text(file.path(dir_crosswalk, "merge_notes.csv"))
missing_notes <- setdiff(footnotes$source_row_key, ranked$source_row_key)
if (length(missing_notes) > 0) {
  stop("merge_notes.csv names rows not in the final files: ",
       paste(missing_notes, collapse = ", "))
}
footnote_notes <- ranked |>
  inner_join(footnotes, by = "source_row_key",
             relationship = "one-to-one") |>
  group_by(across(all_of(key_cols))) |>
  summarise(footnote = paste(note, collapse = " | "), .groups = "drop")

merged <- merged |>
  left_join(footnote_notes, by = key_cols, relationship = "one-to-one") |>
  left_join(dropped_notes, by = key_cols, relationship = "one-to-one") |>
  mutate(notes = case_when(
    !is.na(footnote) & !is.na(dropped_note) ~
      paste(footnote, dropped_note, sep = " | "),
    .default = coalesce(footnote, dropped_note))) |>
  select(-footnote, -dropped_note)

cat("\n=== Notes: rows with notes:", sum(!is.na(merged$notes)),
    "| source footnotes:", nrow(footnotes),
    "| rows with a dropped row's other date or evidence:",
    nrow(dropped_notes), "===\n")

# ---- 6. Switches split across sources ---------------------------------------
cand <- read_text(file.path(dir_reference, "candidates.csv")) |>
  transmute(contest_id, endorsee = candidate, exit = as.Date(exit_date),
            declared = declared == "TRUE")

rows_sw <- merged |>
  filter(record_type == "endorsement",
         !str_detect(endorser_id, "^U\\d{5}$")) |>
  transmute(source_row_key, endorser_id, contest_id, endorsee,
            day = as.Date(date), date_precision) |>
  left_join(cand, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(exit_order = coalesce(exit, as.Date("9999-12-31")))

# TRUE when row x comes before row y
comes_before <- function(day_x, exit_order_x, day_y, exit_order_y) {
  if_else(!is.na(day_x) & !is.na(day_y),
          day_x < day_y | (day_x == day_y & exit_order_x < exit_order_y),
          exit_order_x < exit_order_y)
}

earlier <- inner_join(rows_sw, rows_sw, by = c("endorser_id", "contest_id"),
                      suffix = c("_x", "_y"),
                      relationship = "many-to-many") |>
  filter(source_row_key_x != source_row_key_y) |>
  filter(comes_before(day_x, exit_order_x, day_y, exit_order_y))

superseded <- earlier |>
  select(source_row_key_y, source_row_key_x, day_x, exit_order_x) |>
  inner_join(earlier |>
               select(source_row_key_y, source_row_key_z = source_row_key_x,
                      day_z = day_x, exit_order_z = exit_order_x),
             by = "source_row_key_y", relationship = "many-to-many") |>
  filter(comes_before(day_x, exit_order_x, day_z, exit_order_z)) |>
  distinct(source_row_key_y, source_row_key_x)

merged_order <- earlier |>
  anti_join(superseded, by = c("source_row_key_y", "source_row_key_x")) |>
  group_by(source_row_key = source_row_key_y) |>
  summarise(previous = if (n_distinct(endorsee_x) == 1) first(endorsee_x)
                       else NA_character_,
            own = first(endorsee_y),
            previous_day = max(day_x),
            .groups = "drop") |>
  mutate(merged_previous = if_else(previous == own, NA_character_,
                                   previous)) |>
  select(source_row_key, merged_previous, previous_day)

withdrawals <- merged |>
  filter(record_type == "withdrawal") |>
  transmute(endorser_id, contest_id, merged_previous = endorsee,
            w_day = as.Date(date))

recoded <- rows_sw |>
  inner_join(merged_order, by = "source_row_key",
             relationship = "one-to-one") |>
  filter(!is.na(merged_previous)) |>
  left_join(select(cand, contest_id, merged_previous = endorsee,
                   previous_exit = exit, previous_declared = declared),
            by = c("contest_id", "merged_previous"),
            relationship = "many-to-one") |>
  left_join(withdrawals, by = c("endorser_id", "contest_id",
                                "merged_previous"),
            relationship = "many-to-many") |>
  group_by(source_row_key) |>
  summarise(
    merged_previous = first(merged_previous),
    merged_switch = case_when(
      any(!is.na(w_day) & !is.na(first(day)) & w_day <= first(day) &
            (is.na(first(previous_day)) | w_day >= first(previous_day)))
                                         ~ "after_withdrawal",
      !first(previous_declared)          ~ "after_exit",
      is.na(first(day))                  ~ "after_exit",
      !is.na(first(previous_exit)) &
        first(day) >= first(previous_exit) ~ "after_exit",
      !is.na(first(previous_exit)) & first(date_precision) == "month" &
        format(first(day), "%Y-%m") ==
          format(first(previous_exit), "%Y-%m") ~ "after_exit",
      .default                           = "defection"),
    .groups = "drop")

merged <- merged |>
  left_join(recoded, by = "source_row_key", relationship = "one-to-one") |>
  mutate(source_previous = previous_endorsee,
         source_switch = switch_type,
         previous_endorsee = coalesce(merged_previous, previous_endorsee),
         switch_type = if_else(!is.na(merged_previous), merged_switch,
                               switch_type),
         switch_filled = is.na(source_previous) & !is.na(merged_previous),
         switch_changed = !is.na(source_previous) & !is.na(merged_previous) &
           (source_previous != merged_previous |
              coalesce(source_switch, "") != merged_switch))

cat("\n=== Switches added across sources:", sum(merged$switch_filled),
    "===\n")
merged |>
  filter(switch_filled) |>
  transmute(contest_id, endorser, endorsee, date, previous_endorsee,
            switch_type, kept_from = source_dataset) |>
  arrange(contest_id, endorser) |>
  print(n = Inf, width = Inf)

cat("\n=== Source-coded switches replaced by the merged order:",
    sum(merged$switch_changed), "===\n")
merged |>
  filter(switch_changed) |>
  transmute(contest_id, endorser, endorsee, date, source_previous,
            source_switch, previous_endorsee, switch_type,
            kept_from = source_dataset) |>
  arrange(contest_id, endorser) |>
  print(n = Inf, width = Inf)

cat("\n=== Source-coded switches the merged order cannot place (kept):",
    sum(!is.na(merged$source_previous) & is.na(merged$merged_previous)),
    "===\n")

cat("\n=== Switches in the merged file:", sum(!is.na(merged$switch_type)),
    "| after_exit:", sum(merged$switch_type == "after_exit", na.rm = TRUE),
    "| defection:", sum(merged$switch_type == "defection", na.rm = TRUE),
    "| after_withdrawal:",
    sum(merged$switch_type == "after_withdrawal", na.rm = TRUE), "===\n")

# ---- Write ------------------------------------------------------------------
stopifnot(!anyDuplicated(select(merged, all_of(key_cols))))
merged <- merged |>
  arrange(contest_id, date, endorsee, endorser) |>
  select(contest_id, year, party, endorsee, endorser, endorser_id,
         endorser_type, endorser_description, endorser_state, district,
         date, date_precision, date_raw, weight, record_type,
         previous_endorsee, switch_type, source_dataset, source_row_key,
         also_in_sources, endorsement_evidence, count, endorser_region,
         endorser_ideology, ideological_distance, home_state_endorsement,
         notes)

write_csv(merged, out_path, na = "")
