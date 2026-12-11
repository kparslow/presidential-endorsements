# ==============================================================================
# standardize_source4_ballotpedia.R
#
# Purpose: Stack and standardize Source 4 (Ballotpedia: 2020 and 2024 endorsement
#          pages and the master endorsement table) into the final-schema
#          columns (docs/final_schema.md). A "rough" clean, like Source 3:
#          enough to compare sources; see "Not done here".
#
# Input:   data/03_reviewed/ballotpedia/*_reviewed.csv (3 files, exported
#          from the manual review by scripts/02_review/read_reviewed.R)
#          data/lookups/crosswalks/candidate_names.csv, data/lookups/reference/state_codes.csv
# Output:  data/04_standardized/source4_ballotpedia_standardized.csv
# Also uses: scripts/functions/standardize_state.R, scripts/functions/parse_dates.R
#
# PART 1 explores the stacked data (printout only); PART 2 cleans it.
#
# Decisions (2026-12-04):
#   - source_dataset = "Ballotpedia" for every row; rows identified by
#     src_row_key = "<file>:<row_id>" (e.g. "bp_2024_endorsements:156").
#   - 2012L and 2016L rows (13, master table) are dropped (D and R
#     contests only; `final_schema.md` scope).
#   - Dates: date_raw parsed with parse_dates() (precision "day"). Where the
#     page gives no endorsement date but cites an article, the article's date
#     (source_date) is used with date_precision = "source" (final_schema.md, Open Harmonization Decisions). The
#     master table has no dates ("none").
#   - "October 16, 2026" in date_raw (9 rows, 2024 general tables) is the
#     date the page was saved, shown where Ballotpedia has no date: treated
#     as missing (date NA, "none"); date_raw keeps it.
#   - duplicate_in_page rows (460, 2024 page) are kept; removed when duplicates are resolved during merging.
#   - post_primary stays NA until until it is derived after merging; the page's labels are kept in
#     src_stage (master) and src_page_section (2020 and 2024 pages).
#   - endorser_description is kept as the page wrote it (blank on the 2024
#     general tables and the master table; filled in after merging).
#   - No districts on any Ballotpedia page: district = NA.
#   - endorser_url is kept as src_endorser_url (best matching key when merging;
#     evidence_url -> endorsement_evidence; citation kept as src_citation.
#
# Not done here: source_corrections.csv, fields derived after merging (post_primary,
# previous_endorsee, switch_type, endorser_type, weights, IDs), de-duplication.
# ==============================================================================

library(readr)
library(dplyr)
library(stringr)
library(purrr)
library(tidyr)

source("scripts/functions/paths.R")

in_dir   <- file.path(dir_reviewed, "ballotpedia")
out_path <- file.path(dir_standardized, "source4_ballotpedia_standardized.csv")

explore <- TRUE   # FALSE skips the exploration printout

placeholder_date <- "October 16, 2026"   # page save date, not an endorsement date

source("scripts/functions/standardize_state.R")
source("scripts/functions/parse_dates.R")

# ---- Read and stack ---------------------------------------------------------------
files <- list.files(in_dir, pattern = "_reviewed\\.csv$", full.names = TRUE)
if (length(files) != 3) {
  stop("Expected 3 reviewed files in ", in_dir, ", found ", length(files),
       call. = FALSE)
}

stacked <- map(files, \(f) {
  read_csv(f, col_types = cols(.default = col_character()), na = "") |>
    mutate(src_file = str_remove(basename(f), "_reviewed\\.csv$"), .before = 1)
}) |>
  bind_rows()

raw <- filter(stacked, !review_action %in% "drop")

state_codes <- read_csv(file.path(dir_reference, "state_codes.csv"),
                        col_types = cols(.default = "c"))
cand_names  <- read_csv(file.path(dir_crosswalk, "candidate_names.csv"),
                        col_types = cols(.default = "c"))

# ==============================================================================
# PART 1: Explore the stacked data
# Printout only: nothing here changes the data.
# ==============================================================================

date_pattern <- function(x) {
  x <- str_squish(coalesce(x, ""))
  p <- str_replace_all(str_replace_all(x, "[A-Za-z]+", "A"), "\\d", "9")
  if_else(p == "", "(blank)", p)
}

if (explore) {
  cat("\n=== 1. Rows per file and contest ===\n")
  print(count(raw, src_file, contest_id) |>
          pivot_wider(names_from = src_file, values_from = n, values_fill = 0),
        n = Inf, width = Inf)
  cat("Total:", nrow(raw), "\n")
  
  cat("\n=== 2. Missing values per column, by file ===\n")
  print(raw |>
          group_by(src_file) |>
          summarise(rows = n(),
                    across(c(endorsee, endorser_name, endorser_description,
                             state, date_raw, source_date, evidence_url,
                             endorser_url), \(x) sum(is.na(x))),
                    .groups = "drop"),
        n = Inf, width = Inf)
  
  cat("\n=== 3. date_raw and source_date patterns, by file ===\n")
  print(raw |>
          mutate(date_raw = date_pattern(date_raw),
                 source_date = date_pattern(source_date)) |>
          count(src_file, date_raw, source_date),
        n = Inf, width = Inf)
  cat("Placeholder dates (", placeholder_date, "): ",
      sum(raw$date_raw %in% placeholder_date), "\n", sep = "")
  
  cat("\n=== 4. Page labels used for post_primary later ===\n")
  print(count(raw, src_file, page_section, stage), n = Inf, width = Inf)
  
  cat("\n=== 5. duplicate_in_page (2024 page) ===\n")
  print(count(raw, src_file, duplicate_in_page))
  
  cat("\n=== 6. Values that will need a lookup ===\n")
  st <- str_to_upper(str_squish(raw$state))
  cat("States not in state_codes.csv:",
      paste(sort(unique(st[!is.na(st) & !st %in% state_codes$state_raw])),
            collapse = ", "), "\n")
  cat("Contests outside D/R:",
      paste(unique(raw$contest_id[!str_detect(raw$contest_id, "^\\d{4}[DR]$")]),
            collapse = ", "), "\n")
}

# ==============================================================================
# PART 2: Clean
# ==============================================================================

# D and R contests only.
kept <- filter(raw, str_detect(contest_id, "^\\d{4}[DR]$"))
cat("\nRows dropped as non-D/R contests:", nrow(raw) - nrow(kept), "\n")

std_names <- filter(cand_names, !is.na(candidate)) |>
  select(contest_id, endorsee_raw, candidate)

# Dates: the page's endorsement date, else the cited article's date.
raw_for_parse <- if_else(kept$date_raw %in% placeholder_date, NA_character_,
                         kept$date_raw)
page_date <- parse_dates(raw_for_parse)
src_date  <- parse_dates(kept$source_date)
use_src   <- is.na(page_date$date) & is.na(raw_for_parse) & !is.na(src_date$date)

# Columns mapped to the schema; every other column is kept with an src_ prefix
# (page_section -> src_page_section, stage -> src_stage, citation ->
# src_citation, endorser_url -> src_endorser_url, ...). The pages' own
# endorsee_raw column is kept as src_endorsee_page.
mapped <- c("contest_id", "year", "party", "endorsee", "endorser_name",
            "endorser_description", "state", "district", "date_raw",
            "record_type", "evidence_url")

clean <- kept |>
  rename(any_of(c(src_endorsee_page = "endorsee_raw"))) |>
  rename_with(\(x) paste0("src_", x),
              .cols = !any_of(c(mapped, "src_file", "src_endorsee_page"))) |>
  mutate(
    src_row_key          = paste0(src_file, ":", src_row_id),
    src_endorsee_raw     = str_squish(endorsee),
    src_state_raw        = state,
    endorsement_id       = NA_integer_,
    contest_id           = str_squish(contest_id),
    year                 = as.integer(str_sub(contest_id, 1, 4)),
    party                = str_sub(contest_id, 5, 5),
    endorser             = str_squish(endorser_name),
    endorser_id          = NA_character_,
    endorser_description = str_squish(endorser_description),
    endorser_type        = NA_character_,
    endorser_state       = standardize_state(state, state_codes),
    district             = NA_real_,
    date                 = if_else(use_src, src_date$date, page_date$date),
    date_precision       = case_when(use_src              ~ "source",
                                     !is.na(page_date$date) ~ "day",
                                     TRUE                 ~ "none"),
    post_primary         = NA,
    weight               = NA_real_,
    weight_category      = NA_character_,
    record_type          = coalesce(record_type, "endorsement"),
    previous_endorsee    = NA_character_,
    source_dataset       = "Ballotpedia",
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
  "date_raw given but not parsed (other than the placeholder)" =
    filter(clean, !is.na(date_raw), !date_raw %in% placeholder_date,
           date_precision != "day") |>
    select(src_row_key, date_raw),
  "rows lost between reading and writing" =
    count(kept, src_file, name = "kept") |>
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
cat("\nRows by file and contest:\n")
print(count(clean, src_file, contest_id), n = Inf)

cat("\nRows by file and date_precision:\n")
print(count(clean, src_file, date_precision) |>
        pivot_wider(names_from = date_precision, values_from = n, values_fill = 0))

cat("\nParsed dates outside the contest window",
    "(3 years before the contest year to the contest year):\n")
print(filter(clean, !is.na(date),
             as.integer(format(date, "%Y")) < year - 3 |
               as.integer(format(date, "%Y")) > year) |>
        select(src_row_key, contest_id, endorser, date_raw, date, date_precision),
      n = Inf, width = Inf)

cat("\nStates set to NA from a non-blank value:\n")
print(filter(clean, is.na(endorser_state), !is.na(src_state_raw)) |>
        select(src_row_key, endorser, src_state_raw), n = Inf)

dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
write_csv(clean, out_path, na = "")
cat("\nWritten:", out_path, "(", nrow(clean), "rows )\n")