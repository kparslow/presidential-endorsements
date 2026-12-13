# ==============================================================================
# standardize_source3_dia.R
#
# Purpose: Stack and standardize the Source 3 (Democracy in Action) files that
#          are in scope for version 1, into common formats (docs/final_schema.md).
#
# Scope: Version 1 covers sitting governors, U.S. senators and U.S.
#   representatives (docs/final_schema.md, Endorser scope). Only the four
#   officials pages can contain them, so only these files are read:
#     dia_2008_officials, dia_2012_officials, dia_2016_officials,
#     dia_2020_officials
#   The labor, newspaper and organization files stay in data/03_reviewed/dia/
#   for later versions. Rows within the officials files are not filtered here:
#   statewide officials other than governors (lieutenant governors, attorneys
#   general, ...) are kept and removed when scope is defined.
#
# Input:   data/03_reviewed/dia/<the four files above>_reviewed.csv (exported
#          from the manual review by scripts/02_review/read_reviewed.R)
#          data/lookups/crosswalks/candidate_names.csv,
#          data/lookups/reference/state_codes.csv
# Output:  data/04_standardized/source3_dia_standardized.csv
# Also uses: scripts/functions/standardize_state.R, scripts/functions/parse_dates.R,
#          scripts/functions/standardized_columns.R
#
# PART 1 explores the stacked data (printout only); PART 2 standardizes it
# (formats only; no scope, corrections or IDs).
#
# Decisions (2026-12-03):
#   - source_dataset = "Democracy in Action" for every row. Rows are
#     identified by source_row_key = "<file>:<row_id>" (e.g.
#     "dia_2012_officials:41"); corrections_source3_dia.csv uses it as source_row_key.
#   - Dates: parse_dates() handles MM/DD/YY and "Mon. D, YYYY" / "Month D,
#     YYYY", and a single "Mon. D, YYYY" date inside other text (39 rows in
#     2008 officials, e.g. "Dec. 8, 2006 Daily News"). The text around such a
#     date ("Daily News") is added to src_note. Everything else (blank,
#     month-only, two dates, no year) gets date = NA, date_precision = "none";
#     in-scope rows are settled in the final clean. Two-digit years are 20YY.
#     A date in "switched to X on <date>" is the switch date, not the row's,
#     and is left unparsed (one row, dia_2008_officials:368). date_raw keeps the original.
#   - Page-stated switches (switch_direction, switch_candidate) are kept as
#     src_ columns for previous_endorsee, derived after the sources are merged.
#   - The page's post-primary marker and page-structure columns
#     (section_heading, subsection, table_column, ...) are kept as src_
#     columns; post_primary is derived after the sources are merged.
#   - endorser_description is kept as the page wrote it.
#   - district: "AL" (at large) -> 0, then numeric.
#   - record_type = "endorsement" where missing (older extractions have no
#     record_type column); "retraction" -> "withdrawal".
#   - Relative evidence_url values are kept as written; resolving them is
#     optional, in the final clean.
#
# Fields this source cannot supply, or that later stages fill (endorser_id,
# endorser_type, weight, post_primary, ...), are not written here; see the
# stage table in docs/final_schema.md.
# ==============================================================================

library(readr)
library(dplyr)
library(stringr)
library(purrr)
library(tidyr)

source("scripts/functions/paths.R")

in_dir   <- file.path(dir_reviewed, "dia")
out_path <- file.path(dir_standardized, "source3_dia_standardized.csv")

explore <- TRUE   # FALSE skips the exploration printout

source("scripts/functions/standardize_state.R")
source("scripts/functions/parse_dates.R")

# ---- Read and stack ---------------------------------------------------------------
# Files in scope for version 1 (see header). Named explicitly, so a new file in
# the folder is never read by accident.
in_scope_files <- c("dia_2008_officials", "dia_2012_officials",
                    "dia_2016_officials", "dia_2020_officials")
files <- file.path(in_dir, paste0(in_scope_files, "_reviewed.csv"))
missing_files <- files[!file.exists(files)]
if (length(missing_files) > 0) {
  stop("Reviewed file(s) not found: ", paste(missing_files, collapse = ", "),
       call. = FALSE)
}

# All columns as text. bind_rows() fills columns a file lacks with NA.
stacked <- map(files, \(f) {
  read_csv(f, col_types = cols(.default = col_character()), na = "") |>
    mutate(src_file = str_remove(basename(f), "_reviewed\\.csv$"), .before = 1)
}) |>
  bind_rows()

n_read <- count(stacked, src_file, name = "rows_read")
raw    <- filter(stacked, !review_action %in% "drop")

state_codes <- read_csv(file.path(dir_reference, "state_codes.csv"),
                        col_types = cols(.default = "c"))
cand_names  <- read_csv(file.path(dir_crosswalk, "candidate_names.csv"),
                        col_types = cols(.default = "c"))

# ==============================================================================
# PART 1: Explore the stacked data
# Printout only: nothing here changes the data.
# ==============================================================================

# Date text -> pattern: letters become "A", digits "9" (e.g. "Dec. 6, 2011"
# -> "A. 9, 9999"), so formats can be counted.
date_pattern <- function(x) {
  x <- str_squish(coalesce(x, ""))
  p <- str_replace_all(x, "[A-Za-z]+", "A")
  p <- str_replace_all(p, "\\d", "9")
  if_else(p == "", "(blank)", p)
}

if (explore) {
  cat("\n=== 1. Rows per file (after dropping review_action = 'drop') ===\n")
  print(n_read |>
          left_join(count(raw, src_file, name = "rows_kept"), by = "src_file"),
        n = Inf)
  cat("Total kept:", nrow(raw), "\n")
  
  cat("\n=== 2. Columns present in each file ===\n")
  col_presence <- raw |>
    group_by(src_file) |>
    summarise(across(everything(), \(x) any(!is.na(x))), .groups = "drop") |>
    pivot_longer(-src_file, names_to = "column", values_to = "has_values") |>
    group_by(column) |>
    summarise(n_files = sum(has_values),
              files   = paste(src_file[has_values], collapse = ", "),
              .groups = "drop") |>
    arrange(desc(n_files), column)
  print(col_presence, n = Inf, width = Inf)
  
  cat("\n=== 3. Missing values per column, by file (shared columns only) ===\n")
  shared <- c("endorsee", "endorser_name", "endorser_description", "state",
              "district", "date_raw", "evidence_url", "record_type")
  print(raw |>
          group_by(src_file) |>
          summarise(rows = n(),
                    across(all_of(shared), \(x) sum(is.na(x))),
                    .groups = "drop"),
        n = Inf, width = Inf)
  
  cat("\n=== 4. date_raw patterns (A = letters, 9 = digits) ===\n")
  print(raw |>
          mutate(pattern = date_pattern(date_raw)) |>
          group_by(pattern) |>
          summarise(n = n(), example = first(date_raw),
                    files = paste(unique(src_file), collapse = ", "),
                    .groups = "drop") |>
          arrange(desc(n)),
        n = Inf, width = Inf)
  
  cat("\n=== 5. Rows with a page-stated switch ===\n")
  print(raw |>
          filter(!is.na(switch_direction)) |>
          select(src_file, row_id, endorser_name, endorsee,
                 switch_direction, switch_candidate, date_raw),
        n = Inf, width = Inf)
  
  cat("\n=== 6. note values ===\n")
  print(raw |>
          filter(!is.na(note)) |>
          count(note, sort = TRUE),
        n = 50, width = Inf)
  
  cat("\n=== 7. Values that will need a lookup ===\n")
  st <- str_to_upper(str_squish(raw$state))
  cat("States not in state_codes.csv:",
      paste(sort(unique(st[!is.na(st) & !st %in% state_codes$state_raw])),
            collapse = ", "), "\n")
  cat("Districts that are not numbers:",
      paste(sort(unique(raw$district[!is.na(raw$district) &
                                       !str_detect(raw$district, "^\\d+$")])),
            collapse = ", "), "\n")
  cat("record_type values:\n"); print(count(raw, src_file, record_type), n = Inf)
}

# ==============================================================================
# PART 2: Standardize
# ==============================================================================

std_names <- filter(cand_names, !is.na(candidate)) |>
  select(contest_id, endorsee_raw, candidate)

# Columns mapped to the schema. Every other column is kept with an src_
# prefix (row_id -> src_row_id, switch_direction -> src_switch_direction,
# post_primary -> src_post_primary, section_heading -> src_section_heading,
# ...). Two pages have their own endorsee_raw column (the page's label, e.g.
# "BUSH"); it is kept as src_endorsee_page so it does not clash with
# src_endorsee_raw below.
mapped <- c("contest_id", "year", "party", "endorsee", "endorser_name",
            "endorser_description", "state", "district", "date_raw",
            "record_type", "evidence_url")

dated <- parse_dates(raw$date_raw)
# A date in "switched to X on <date>" is the date of the switch, not of this
# row's endorsement (dia_2008_officials:368, Butterfield); leave it unparsed.
switch_only <- str_detect(str_squish(raw$date_raw),
                          regex("^switched to", ignore_case = TRUE)) %in% TRUE
dated$date[switch_only]           <- as.Date(NA)
dated$date_precision[switch_only] <- "none"
dated$date_text[switch_only]      <- NA_character_

clean <- raw |>
  rename(any_of(c(src_endorsee_page = "endorsee_raw"))) |>
  rename_with(\(x) paste0("src_", x),
              .cols = !any_of(c(mapped, "src_file", "src_endorsee_page"))) |>
  mutate(
    source_row_key       = paste0(src_file, ":", src_row_id),
    src_endorsee_raw     = str_squish(endorsee),
    src_state_raw        = state,
    src_district_raw     = district,
    contest_id           = str_squish(contest_id),
    year                 = as.integer(str_sub(contest_id, 1, 4)),
    party                = str_sub(contest_id, 5, 5),
    endorser             = str_squish(endorser_name),
    endorser_description = str_squish(endorser_description),
    endorser_state       = standardize_state(state, state_codes),
    district             = suppressWarnings(as.numeric(
      if_else(str_to_upper(str_squish(district)) == "AL",
              "0", str_squish(district)))),
    date                 = dated$date,
    date_precision       = dated$date_precision,
    # Text around a date found inside date_raw goes into the notes, after
    # any note the page already gave ("known earlier; formally announced").
    src_note             = case_when(
      is.na(dated$date_text) ~ src_note,
      is.na(src_note)        ~ dated$date_text,
      TRUE ~ paste(src_note, dated$date_text, sep = "; ")),
    record_type          = case_when(record_type == "retraction" ~ "withdrawal",
                                     is.na(record_type)        ~ "endorsement",
                                     .default = record_type),
    source_dataset       = "Democracy in Action",
    endorsement_evidence = evidence_url
  ) |>
  left_join(std_names, by = c("contest_id", "src_endorsee_raw" = "endorsee_raw")) |>
  mutate(endorsee = candidate) |>
  select(-candidate, -endorser_name, -state, -evidence_url)

source("scripts/functions/standardized_columns.R")
clean <- select(clean, any_of(std_cols), starts_with("src_"))

# ---- Checks -----------------------------------------------------------------------
problems <- list(
  "endorsee not in candidate_names.csv" =
    filter(clean, is.na(endorsee)) |> distinct(contest_id, src_endorsee_raw),
  "source_row_key not unique" =
    filter(clean, duplicated(source_row_key) | duplicated(source_row_key, fromLast = TRUE)) |>
    select(source_row_key),
  "district is not a number" =
    filter(clean, !is.na(src_district_raw) & is.na(district)) |>
    select(source_row_key, src_district_raw),
  "contest_id is not D or R" =
    filter(clean, !str_detect(contest_id, "^\\d{4}[DR]$")) |>
    select(source_row_key, contest_id),
  "state is not a postal code" =
    filter(clean, !is.na(endorser_state),
           !endorser_state %in% state_codes$state_code[state_codes$note == "postal code"]) |>
    distinct(src_state_raw, endorser_state),
  "rows lost between reading and writing" =
    count(raw, src_file, name = "kept") |>
    left_join(count(clean, src_file, name = "written"), by = "src_file") |>
    filter(kept != written)
)
problems <- problems[vapply(problems, nrow, integer(1)) > 0]
if (length(problems) > 0) {
  for (p in names(problems)) {
    cat("\nProblem:", p, "\n"); print(problems[[p]], n = Inf)
  }
  stop("Fix the problems above before writing the output.", call. = FALSE)
}

# ---- Report and write ------------------------------------------------------------
cat("\n=== Report ===\n")
cat("\nRows by contest:\n")
print(count(clean, contest_id), n = Inf)

cat("\nRows by date_precision:\n")
print(count(clean, date_precision))

cat("\ndate_raw values left unparsed (date = NA):\n")
print(filter(clean, is.na(date)) |>
        count(date_raw, sort = TRUE), n = Inf, width = Inf)

cat("\nParsed dates outside the contest window",
    "(3 years before the contest year to the contest year):\n")
print(filter(clean, !is.na(date),
             as.integer(format(date, "%Y")) < year - 3 |
               as.integer(format(date, "%Y")) > year) |>
        select(source_row_key, contest_id, endorser, date_raw, date),
      n = Inf, width = Inf)

cat("\nStates set to NA from a non-blank value:\n")
print(filter(clean, is.na(endorser_state), !is.na(src_state_raw)) |>
        select(source_row_key, endorser, src_state_raw), n = Inf)

dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
write_csv(clean, out_path, na = "")
cat("\nWritten:", out_path, "(", nrow(clean), "rows )\n")