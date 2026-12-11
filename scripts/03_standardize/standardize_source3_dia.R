# ==============================================================================
# standardize_source3_dia.R
#
# Purpose: Stack and standardize Source 3 (Democracy in Action, 11 pages, 2004-2020)
#          into the final-schema columns (docs/final_schema.md). This is a
#          "rough" clean: enough to compare sources; see "Not done here".
#
# Input: data/03_reviewed/dia/*_reviewed.csv (11 files,
#         exported from the manual review by scripts/02_review/read_reviewed.R)
#         data/lookups/crosswalks/candidate_names.csv, data/lookups/reference/state_codes.csv
# Output:  data/04_standardized/source3_dia_standardized.csv
# Also uses: scripts/functions/standardize_state.R, scripts/functions/parse_dates.R
#
# PART 1 explores the stacked data (printout only); PART 2 cleans it.
#
# Decisions (2026-12-03):
#   - source_dataset = "Democracy in Action" for every row. Rows are
#     identified by src_row_key = "<file>:<row_id>" (e.g.
#     "dia_2012_officials:41"); source_corrections.csv uses it as row_id.
#   - Dates: parse_dates() handles MM/DD/YY and "Mon. D, YYYY" / "Month D,
#     YYYY", and a single "Mon. D, YYYY" date inside other text (39 rows in
#     2008 officials, e.g. "Dec. 8, 2006 Daily News"). The text around such a
#     date ("Daily News") is added to src_note. Everything else (blank,
#     month-only, two dates, no year) gets date = NA, date_precision = "none"
#     for now. Two-digit years are 20YY. Dates taken from text are not
#     flagged; date_raw keeps the original.
#   - Page-stated switches (switch_direction, switch_candidate) are kept as
#     src_ columns for previous_endorsee, derived after merging.
#   - The page's own post-primary marker and page-structure columns
#     (section_heading, subsection, org_info, table_column, ...) are kept as
#     src_ columns; post_primary stays NA until after merging.
#   - endorser_description is kept as the page wrote it.
#   - district: "AL" (at large) -> 0, then numeric.
#   - record_type = "endorsement" where missing (the six September 2026
#     extractions have no record_type column).
#   - Relative evidence_url values are kept as written (page URLs not yet
#     recorded in data_sources.md).
#
# Not done here: rare date formats, source_corrections.csv, resolving
# relative links, fields derived after merging, de-duplication against other sources.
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
files <- list.files(in_dir, pattern = "_reviewed\\.csv$", full.names = TRUE)
if (length(files) != 11) {
  stop("Expected 11 reviewed files in ", in_dir, ", found ", length(files),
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
# PART 2: Clean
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

clean <- raw |>
  rename(any_of(c(src_endorsee_page = "endorsee_raw"))) |>
  rename_with(\(x) paste0("src_", x),
              .cols = !any_of(c(mapped, "src_file", "src_endorsee_page"))) |>
  mutate(
    src_row_key          = paste0(src_file, ":", src_row_id),
    src_endorsee_raw     = str_squish(endorsee),
    src_state_raw        = state,
    src_district_raw     = district,
    endorsement_id       = NA_integer_,
    contest_id           = str_squish(contest_id),
    year                 = as.integer(str_sub(contest_id, 1, 4)),
    party                = str_sub(contest_id, 5, 5),
    endorser             = str_squish(endorser_name),
    endorser_id          = NA_character_,
    endorser_description = str_squish(endorser_description),
    endorser_type        = NA_character_,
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
    post_primary         = NA,
    weight               = NA_real_,
    weight_category      = NA_character_,
    record_type          = case_match(record_type, "retraction" ~ "withdrawal",
                                      NA ~ "endorsement", .default = record_type),
    previous_endorsee    = NA_character_,
    source_dataset       = "Democracy in Action",
    also_in_sources      = NA_character_,
    endorsement_evidence = evidence_url,
    count                  = NA_real_,
    endorser_region        = NA_character_,
    endorser_ideology      = NA_real_,
    ideological_distance   = NA_real_,
    home_state_endorsement = NA
  ) |>
  left_join(std_names, by = c("contest_id", "src_endorsee_raw" = "endorsee_raw")) |>
  mutate(endorsee = candidate) |>
  select(-candidate, -endorser_name, -state, -evidence_url)

# Same columns, in the same order, as the Source 1 output; src_ columns last.
s1_cols <- names(read_csv(file.path(dir_standardized, "source1_party_decides_standardized.csv"),
                          n_max = 0, show_col_types = FALSE))
s1_cols <- s1_cols[!str_starts(s1_cols, "src_")]
clean <- select(clean, all_of(s1_cols), starts_with("src_"))

# ---- Checks -----------------------------------------------------------------------
problems <- list(
  "endorsee not in candidate_names.csv" =
    filter(clean, is.na(endorsee)) |> distinct(contest_id, src_endorsee_raw),
  "src_row_key not unique" =
    filter(clean, duplicated(src_row_key) | duplicated(src_row_key, fromLast = TRUE)) |>
    select(src_row_key),
  "district is not a number" =
    filter(clean, !is.na(src_district_raw) & is.na(district)) |>
    select(src_row_key, src_district_raw),
  "contest_id is not D or R" =
    filter(clean, !str_detect(contest_id, "^\\d{4}[DR]$")) |>
    select(src_row_key, contest_id),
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
        select(src_row_key, contest_id, endorser, date_raw, date),
      n = Inf, width = Inf)

cat("\nStates set to NA from a non-blank value:\n")
print(filter(clean, is.na(endorser_state), !is.na(src_state_raw)) |>
        select(src_row_key, endorser, src_state_raw), n = Inf)

dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
write_csv(clean, out_path, na = "")
cat("\nWritten:", out_path, "(", nrow(clean), "rows )\n")