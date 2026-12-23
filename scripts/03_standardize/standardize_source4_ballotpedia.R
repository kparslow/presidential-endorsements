# ==============================================================================
# standardize_source4_ballotpedia.R
#
# Purpose: Stack and standardize Source 4 (Ballotpedia) into common formats
#          (docs/final_schema.md). Formats only: no scope, corrections, IDs or
#          de-duplication.
#
# Files: all four reviewed files are read.
#   - bp_2020_crossparty, bp_2024_endorsements: the dated endorsement pages.
#   - bp_2016_endorsements: the 2016 page (added 2026-12-23). It gives the
#     month of each endorsement and links most entries to an article; the
#     article's date is taken from its URL at extraction (source_date).
#   - bp_master_endorsements: Ballotpedia's master table (no dates, offices or
#     states). It is the only Source 4 file for 2012. Its 2016, 2020 and 2024
#     rows mostly repeat the dated pages, but some (e.g. 2024D primary
#     endorsements) appear only here.
#   Within-source duplicates are removed in the final clean, not here: repeated
#   rows on the 2024 page (src_duplicate_in_page), and master rows that match a
#   dated-page row on src_endorser_url + endorsee + contest_id (the page row is
#   kept, since it has the date).
#
# Input:   data/03_reviewed/ballotpedia/*_reviewed.csv (4 files, exported
#          from the manual review by scripts/02_review/read_reviewed.R)
#          data/lookups/crosswalks/candidate_names.csv,
#          data/lookups/reference/state_codes.csv
# Output:  data/04_standardized/source4_ballotpedia_standardized.csv
# Also uses: scripts/functions/standardize_state.R, scripts/functions/parse_dates.R,
#          scripts/functions/standardized_columns.R
#
# PART 1 explores the stacked data (printout only); PART 2 standardizes it.
#
# Decisions (2026-12-12):
#   - source_dataset = "Ballotpedia" for every row. Rows are identified by
#     source_row_key = "<file>:<row_id>" (e.g. "bp_2024_endorsements:156");
#     corrections_source4_ballotpedia.csv uses it as source_row_key.
#   - 2012L, 2016L and 2016G rows (34: 13 master table, 21 on the 2016 page)
#     are dropped: D and R contests only (docs/final_schema.md).
#   - Dates, in this order:
#       1. date_raw as a full date, parsed with parse_dates() ("day");
#       2. else the cited article's date (source_date) ("source");
#       3. else date_raw as a month ("July 2016", "September, 2015"), coded
#          as the first of the month ("month");
#       4. else NA ("none"). The master table has no dates.
#     Step 2 comes before step 3 (decision 2026-12-23): on the 2016 page the
#     article's date is used even where its month differs from the page's;
#     date_raw keeps the page's month. source_date is written as text
#     ("September 9, 2024") on the 2020 and 2024 pages and as YYYY-MM-DD on
#     the 2016 page; both are read.
#   - "October 16, 2026" in date_raw (9 rows, 2024 general tables) is the
#     date the page was saved, shown where Ballotpedia has no date: treated
#     as missing (date NA, "none"); date_raw keeps it.
#   - The page's stage labels are kept as src_stage (master) and
#     src_page_section (2020 and 2024 pages); post_primary is derived after
#     the sources are merged.
#   - endorser_description is kept as the page wrote it (blank on the 2024
#     general tables and the master table).
#   - endorser_url is kept as src_endorser_url (the best key for matching
#     endorsers); citation is kept as src_citation.
#   - endorsement_evidence = evidence_url with HTML tags (<p>...</p>) removed.
#     Values that are not evidence ("source not available", "N/A",
#     "No footnote") become NA.
#
# Fields this source cannot supply, or that later stages fill (district,
# endorser_id, endorser_type, weight, post_primary, ...), are not written
# here; see the stage table in docs/final_schema.md.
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
n_files <- 4      # reviewed files expected in in_dir

placeholder_date <- "October 16, 2026"   # page save date, not an endorsement date
no_evidence      <- c("source not available", "N/A", "No footnote")

source("scripts/functions/standardize_state.R")
source("scripts/functions/parse_dates.R")

# ---- Read and stack ---------------------------------------------------------------
files <- list.files(in_dir, pattern = "_reviewed\\.csv$", full.names = TRUE)
if (length(files) != n_files) {
  stop("Expected ", n_files, " reviewed files in ", in_dir, ", found ",
       length(files), call. = FALSE)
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
# PART 2: Standardize
# ==============================================================================

# D and R contests only.
kept <- filter(raw, str_detect(contest_id, "^\\d{4}[DR]$"))
cat("\nRows dropped as non-D/R contests:", nrow(raw) - nrow(kept), "\n")

std_names <- filter(cand_names, !is.na(candidate)) |>
  select(contest_id, endorsee_raw, candidate)

# Month-only text ("July 2016", "September, 2015") -> first of the month.
# parse_dates() returns NA for these, so they are read here.
parse_month <- function(x) {
  m <- str_match(str_squish(x),
                 paste0("^(", paste(month.name, collapse = "|"), "),? (\\d{4})$"))
  as.Date(if_else(is.na(m[, 1]), NA_character_,
                  sprintf("%s-%02d-01", m[, 3], match(m[, 2], month.name))),
          format = "%Y-%m-%d")
}

# source_date: text dates via parse_dates(); YYYY-MM-DD (2016 page) directly.
parse_source_date <- function(x) {
  iso <- if_else(str_detect(coalesce(x, ""), "^\\d{4}-\\d{2}-\\d{2}$"), x,
                 NA_character_)
  coalesce(parse_dates(x)$date, as.Date(iso, format = "%Y-%m-%d"))
}

# Dates, in the order set out in the header: day, source, month, none.
raw_for_parse <- if_else(kept$date_raw %in% placeholder_date, NA_character_,
                         kept$date_raw)
day_date   <- parse_dates(raw_for_parse)$date
src_date   <- parse_source_date(kept$source_date)
month_date <- parse_month(raw_for_parse)

precision_kept <- case_when(!is.na(day_date)   ~ "day",
                            !is.na(src_date)   ~ "source",
                            !is.na(month_date) ~ "month",
                            TRUE               ~ "none")
date_kept <- case_when(precision_kept == "day"    ~ day_date,
                       precision_kept == "source" ~ src_date,
                       precision_kept == "month"  ~ month_date)

# The page's month for every row, for the checks and report below.
page_month <- tibble(source_row_key = paste0(kept$src_file, ":", kept$row_id),
                     month_from_page = month_date)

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
    source_row_key       = paste0(src_file, ":", src_row_id),
    src_endorsee_raw     = str_squish(endorsee),
    src_state_raw        = state,
    contest_id           = str_squish(contest_id),
    year                 = as.integer(str_sub(contest_id, 1, 4)),
    party                = str_sub(contest_id, 5, 5),
    endorser             = str_squish(endorser_name),
    endorser_description = str_squish(endorser_description),
    endorser_state       = standardize_state(state, state_codes),
    date                 = date_kept,
    date_precision       = precision_kept,
    record_type          = coalesce(record_type, "endorsement"),
    source_dataset       = "Ballotpedia",
    endorsement_evidence = str_squish(str_remove_all(evidence_url, "<[^>]+>")),
    endorsement_evidence = if_else(endorsement_evidence %in% c(no_evidence, ""),
                                   NA_character_, endorsement_evidence)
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
  "date_raw given but not read as a day or a month (other than the placeholder)" =
    left_join(clean, page_month, by = "source_row_key") |>
    filter(!is.na(date_raw), !date_raw %in% placeholder_date,
           date_precision == "none" |
             (date_precision == "source" & is.na(month_from_page))) |>
    select(source_row_key, date_raw),
  "source_date given but not parsed" =
    filter(clean, !is.na(src_source_date),
           is.na(parse_source_date(src_source_date))) |>
    select(source_row_key, src_source_date),
  "state is not a postal code" =
    filter(clean, !is.na(endorser_state),
           !endorser_state %in% state_codes$state_code[state_codes$note == "postal code"]) |>
    distinct(src_state_raw, endorser_state),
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

cat("\nArticle dates (source) in a different month from the page's month",
    "(the article date is used):\n")
print(left_join(clean, page_month, by = "source_row_key") |>
        filter(date_precision == "source", !is.na(month_from_page),
               format(date, "%Y-%m") != format(month_from_page, "%Y-%m")) |>
        select(source_row_key, endorser, endorsee, date_raw, date),
      n = Inf, width = Inf)

cat("\nendorsement_evidence values that do not start with http:\n")
print(filter(clean, !is.na(endorsement_evidence),
             !str_detect(endorsement_evidence, "^https?://")) |>
        count(endorsement_evidence, sort = TRUE), n = Inf, width = Inf)

cat("\nParsed dates outside the contest window",
    "(3 years before the contest year to the contest year):\n")
print(filter(clean, !is.na(date),
             as.integer(format(date, "%Y")) < year - 3 |
               as.integer(format(date, "%Y")) > year) |>
        select(source_row_key, contest_id, endorser, date_raw, date, date_precision),
      n = Inf, width = Inf)

cat("\nStates set to NA from a non-blank value:\n")
print(filter(clean, is.na(endorser_state), !is.na(src_state_raw)) |>
        select(source_row_key, endorser, src_state_raw), n = Inf)

dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
write_csv(clean, out_path, na = "")
cat("\nWritten:", out_path, "(", nrow(clean), "rows )\n")