# ==============================================================================
# standardize_source2_fivethirtyeight.R
#
# Purpose: Standardize Source 2 (FiveThirtyEight presidential primary endorsements,
#          1972-2012) into the final-schema columns (docs/final_schema.md).
#
# Input:   data/00_raw/fivethirtyeight/prez_primary_endorsements_1972-2012.xlsx, sheet "Raw data"
#          (local only: excluded from the public repo; see data_sources.md)
#          data/lookups/crosswalks/candidate_names.csv, data/lookups/reference/state_codes.csv
# Output:  data/04_standardized/source2_fivethirtyeight_standardized.csv
#
# What this script does (formats only; no scope, corrections or IDs):
#   - Reads the "Raw data" sheet as text (3,422 rows); prints an exploration
#     of it (set explore = FALSE to skip).
#   - Restores 7 endorser names whose accented letters were lost in the
#     distributed file; stops on any other damaged name.
#   - Trims every value (str_squish); upper-cases contest; converts Excel day
#     counts to dates (all exact: date_precision = "day").
#   - record_type = "withdrawal" where count < 0 (provisional; classified
#     after the sources are merged, see final_schema.md).
#   - endorser_state via standardize_state(); endorsee via candidate_names.csv.
#   - source -> endorsement_evidence; points and url are not kept as schema
#     fields (points stays as src_points for checks).
#   - source_row_key = "fivethirtyeight:<n>", n = data row in the raw sheet
#     (Excel row minus 1); corrections_source2_fivethirtyeight.csv uses this key.
#
# Fields this source cannot supply, or that later stages fill (endorser_id,
# endorser_type, weight, post_primary, ...), are not written here; see the
# stage table in docs/final_schema.md.
# ==============================================================================

library(readxl)
library(readr)
library(dplyr)
library(stringr)
library(purrr)
library(tidyr)

source("scripts/functions/paths.R")

in_path  <- file.path(dir_raw, "fivethirtyeight", "prez_primary_endorsements_1972-2012.xlsx")
out_path <- file.path(dir_standardized, "source2_fivethirtyeight_standardized.csv")

explore <- TRUE   # FALSE skips the exploration printout

if (!file.exists(in_path)) {
  stop("Source 2 raw file not found: ", in_path, "\nIt is not in the public ",
       "repo; run this script on the computer that has the file.", call. = FALSE)
}

# ---- Read ------------------------------------------------------------------------
# All columns as text, as for Source 1. Dates arrive as Excel day counts.
raw <- read_excel(in_path, sheet = "Raw data", col_types = "text")
stopifnot(nrow(raw) == 3422)

state_codes <- read_csv(file.path(dir_reference, "state_codes.csv"),
                        col_types = cols(.default = "c"))
cand_names  <- read_csv(file.path(dir_crosswalk, "candidate_names.csv"),
                        col_types = cols(.default = "c"))

# ==============================================================================
# PART 1: Explore the raw data
# Printout only: nothing here changes the data.
# ==============================================================================

is_blank_like <- function(x) !is.na(x) & str_trim(x) == ""
has_edge_ws   <- function(x) !is.na(x) & x != str_trim(x) & str_trim(x) != ""
is_number     <- function(x) str_detect(str_trim(x), "^-?\\d*\\.?\\d+(e-?\\d+)?$")
excel_date    <- function(x) {          # Excel day count -> Date; else NA
  n <- suppressWarnings(as.numeric(x))
  as.Date(floor(n), origin = "1899-12-30")
}

if (explore) {
  cat("\n=== 1. Size ===\n")
  cat("Sheets in file:", paste(excel_sheets(in_path), collapse = ", "), "\n")
  cat("Rows:", nrow(raw), "| columns:", ncol(raw), "\n")
  cat("Columns:", paste(names(raw), collapse = ", "), "\n")
  cat("Exact duplicate rows:", sum(duplicated(raw)), "\n")
  
  cat("\n=== 2. Missing and blank-like values per column ===\n")
  cat("n_na: empty cells; n_blank_like: only spaces;",
      "n_edge_space: leading/trailing spaces\n")
  col_summary <- tibble(
    column       = names(raw),
    n_na         = vapply(raw, \(x) sum(is.na(x)), integer(1)),
    n_blank_like = vapply(raw, \(x) sum(is_blank_like(x)), integer(1)),
    n_edge_space = vapply(raw, \(x) sum(has_edge_ws(x)), integer(1)),
    n_distinct   = vapply(raw, \(x) n_distinct(x, na.rm = TRUE), integer(1))
  ) |>
    mutate(pct_missing = round(100 * (n_na + n_blank_like) / nrow(raw), 1))
  print(col_summary, n = Inf)
  
  cat("\n=== 3. Rows per contest (as written; watch for case variants) ===\n")
  print(count(raw, contest), n = Inf)
  
  cat("\n=== 4. Dates ===\n")
  d <- excel_date(raw$date)
  cat("Values that are not Excel dates:\n")
  print(filter(raw, is.na(d)) |> count(date, sort = TRUE), n = Inf)
  cat("\nDate range per contest:\n")
  print(raw |> mutate(d = d) |>
          group_by(contest) |>
          summarise(first = min(d, na.rm = TRUE), last = max(d, na.rm = TRUE),
                    n_no_date = sum(is.na(d))), n = Inf)
  cat("\nDates outside the 3 years before the contest year to the contest year:\n")
  print(raw |> mutate(d = d, year = as.integer(str_sub(contest, 1, 4))) |>
          filter(!is.na(d),
                 as.integer(format(d, "%Y")) < year - 3 |
                   as.integer(format(d, "%Y")) > year) |>
          select(contest, endorser, endorsee, date, d), n = Inf)
  
  cat("\n=== 5. count and points ===\n")
  for (col in c("count", "points")) {
    cat("\n", col, " (non-numeric values in quotes):\n", sep = "")
    print(table(if_else(is_number(raw[[col]]), raw[[col]],
                        paste0("'", raw[[col]], "'")), useNA = "ifany"))
  }
  cat("\ncount x points for negative values (withdrawals):\n")
  print(filter(raw, as.numeric(count) < 0 | as.numeric(points) < 0) |>
          count(count, points))
  
  cat("\n=== 6. Withdrawal rows and the endorsement they retract ===\n")
  retr <- filter(raw, as.numeric(count) < 0 | as.numeric(points) < 0)
  print(raw |>
          semi_join(retr, by = c("contest", "endorser")) |>
          mutate(d = excel_date(date)) |>
          select(contest, endorser, endorsee, d, count, points) |>
          arrange(contest, endorser, d), n = Inf)
  
  cat("\n=== 7. State values not in state_codes.csv (after upper-casing) ===\n")
  st <- str_to_upper(str_squish(raw$state))
  cat("Lower-case values:", sum(!is.na(raw$state) & raw$state != st), "\n")
  print(tibble(state = raw$state, state_up = st) |>
          filter(!is.na(state_up), !state_up %in% state_codes$state_raw) |>
          count(state, sort = TRUE), n = Inf)
  
  cat("\n=== 8. Endorsee spellings not in candidate_names.csv ===\n")
  print(raw |>
          transmute(contest_id = str_to_upper(contest),
                    endorsee_raw = str_squish(endorsee)) |>
          distinct() |>
          anti_join(filter(cand_names, !is.na(candidate)),
                    by = c("contest_id", "endorsee_raw")), n = Inf)
  
  cat("\n=== 9. description (used later for Appendix B weights) ===\n")
  cat("Distinct values:", n_distinct(raw$description), "\n")
  print(count(raw, description, sort = TRUE), n = 60)
  
  cat("\n=== 10. source and url ===\n")
  cat("Non-empty url values:", sum(!is.na(raw$url)), "\n")
  cat("Missing source by contest:\n")
  print(filter(raw, is.na(source)) |> count(contest))
  cat("\nMost common source values:\n")
  print(count(raw, source, sort = TRUE), n = 25)
  
  cat("\n=== 11. Same endorser listed more than once in a contest ===\n")
  cat("(switches, withdrawals, or duplicates to check)\n")
  print(raw |>
          add_count(contest, endorser, name = "n_listed") |>
          filter(n_listed > 1) |>
          mutate(d = excel_date(date)) |>
          select(contest, endorser, endorsee, d, count, points) |>
          arrange(contest, endorser, d), n = 80)
}

# ==============================================================================
# PART 2: Standardize
#
# Decisions (from the PART 1 output, 2026-12-02):
#   - All 3,422 dates are real Excel dates: date_precision = "day". The nine
#     January 1 dates may be stand-ins for a list date, but no rule separates
#     them from real dates; kept as given (data_sources.md, Source 2 issues).
#   - record_type = "withdrawal" where count < 0 (all 410 have count = -1).
#     endorsee on a withdrawal is the candidate whose endorsement is
#     withdrawn. Switches (previous_endorsee) are derived after merging.
#   - count kept as given, including the one group row (count = 3, "Unknown",
#     1996R; the same row is in Source 1).
#   - points dropped: it is a weight by office (rep 1, senator 5, governor 10)
#     and carries no information beyond description. weight comes from
#     Appendix B, at the merged final clean.
#   - description kept as endorser_description (3 values: U.S.
#     Representative, U.S. Senator, Governor).
#   - source (the citation Source 2 gives, e.g. a news outlet or "Marty
#     Cohen (The Party Decides)") -> endorsement_evidence. 48 rows blank
#     (2008D/R).
#   - url is empty: dropped.
#   - state upper-cased and standardized via state_codes.csv.
#   - endorsee standardized via candidate_names.csv.
#   - No district in Source 2: NA.
# ==============================================================================

source("scripts/functions/standardize_state.R")

# Accented letters were lost in the FiveThirtyEight file before it was
# distributed: each shows as "ÔøΩ" (once or twice per letter), so the letter
# cannot be recovered from the file. Known names are restored by hand; an
# unknown damaged name stops the script. (\u escapes keep this line safe
# whatever encoding the script file is opened in.)
lost <- "(\u00d4\u00f8\u03a9)+"
name_fixes <- c(
  "Ra?l M. Grijalva" = "Ra\u00fal M. Grijalva",
  "Linda S?nchez"    = "Linda S\u00e1nchez",
  "Andr? Carson"     = "Andr\u00e9 Carson",
  "Jos? Serrano"     = "Jos\u00e9 Serrano",
  "Nydia Vel?zquez"  = "Nydia Vel\u00e1zquez",
  "Rub?n Hinojosa"   = "Rub\u00e9n Hinojosa",
  "Luis Fortu?o"     = "Luis Fortu\u00f1o"
)
damaged <- str_replace_all(raw$endorser, lost, "?")
unknown <- unique(raw$endorser[str_detect(raw$endorser, lost) &
                                 !damaged %in% names(name_fixes)])
if (length(unknown) > 0) {
  stop("Damaged names not in name_fixes: ", paste(unknown, collapse = "; "),
       call. = FALSE)
}
raw <- mutate(raw, endorser = if_else(damaged %in% names(name_fixes),
                                      unname(name_fixes[damaged]), endorser))
cat("Damaged names restored:", sum(damaged %in% names(name_fixes)), "\n")

std_names <- filter(cand_names, !is.na(candidate)) |>
  select(contest_id, endorsee_raw, candidate)

clean <- raw |>
  mutate(across(everything(), str_squish)) |>
  transmute(
    contest_id           = str_to_upper(contest),
    year                 = as.integer(str_sub(contest_id, 1, 4)),
    party                = str_sub(contest_id, 5, 5),
    src_endorsee_raw     = endorsee,
    endorser             = endorser,
    endorser_description = description,
    endorser_state       = standardize_state(state, state_codes),
    date                 = excel_date(date),
    date_precision       = "day",
    date_raw             = format(date, "%Y-%m-%d"),
    record_type          = if_else(as.numeric(count) < 0, "withdrawal",
                                   "endorsement"),
    source_dataset       = "FiveThirtyEight",
    endorsement_evidence = source,
    # Supplementary fields
    count                  = as.numeric(count),
    # Source-specific columns for later steps
    source_row_key = paste0("fivethirtyeight:", row_number()),   # data row in the raw sheet
    src_state_raw  = state,
    src_points     = as.numeric(points)
  ) |>
  left_join(std_names, by = c("contest_id", "src_endorsee_raw" = "endorsee_raw")) |>
  mutate(endorsee = candidate, .after = party) |>
  select(-candidate)

source("scripts/functions/standardized_columns.R")
clean <- select(clean, any_of(std_cols), starts_with("src_"))

# ---- Checks -----------------------------------------------------------------------
problems <- list(
  "endorsee not in candidate_names.csv" =
    filter(clean, is.na(endorsee)) |> distinct(contest_id, src_endorsee_raw),
  "date missing" =
    filter(clean, is.na(date)) |> select(source_row_key, date_raw),
  "count is not a number" =
    filter(clean, is.na(count)) |> select(source_row_key),
  "withdrawal sign of count and points disagree" =
    filter(clean, sign(count) != sign(src_points)) |>
    select(source_row_key, count, src_points),
  "source_row_key not unique" =
    filter(clean, duplicated(source_row_key)) |> select(source_row_key),
  "contest_id not a D or R contest" =
    filter(clean, !str_detect(contest_id, "^\\d{4}[DR]$")) |> distinct(contest_id),
  "state is not a postal code" =
    filter(clean, !is.na(endorser_state),
           !endorser_state %in% state_codes$state_code[state_codes$note == "postal code"]) |>
    distinct(src_state_raw, endorser_state)
)
problems <- problems[vapply(problems, nrow, integer(1)) > 0]
if (length(problems) > 0) {
  for (p in names(problems)) {
    cat("\nProblem:", p, "\n"); print(problems[[p]], n = Inf)
  }
  stop("Fix the problems above before writing the output.", call. = FALSE)
}

# ---- Withdrawals in summary (replaces reading sections 6 and 11 row by row) ---
# For each withdrawal: did the same endorser endorse the same candidate
# earlier in the contest, and endorse a different candidate later?

if (explore) {
endorsements <- filter(clean, record_type == "endorsement") |>
  select(contest_id, endorser, endorser_state, endorsee, e_date = date)    # 1

withdrawals <- filter(clean, record_type == "withdrawal") |>
  select(source_row_key, contest_id, endorser, endorser_state, endorsee,   # 2
         r_date = date)

withdrawal_summary <- withdrawals |>
  mutate(
    earlier_same = map_lgl(seq_len(n()), \(i) any(
      endorsements$contest_id     == contest_id[i] &
        endorsements$endorser       == endorser[i] &
        endorsements$endorser_state == endorser_state[i] &                   # 3
        endorsements$endorsee       == endorsee[i] &
        endorsements$e_date        <= r_date[i])),
    later_other = map_lgl(seq_len(n()), \(i) any(
      endorsements$contest_id     == contest_id[i] &
        endorsements$endorser       == endorser[i] &
        endorsements$endorser_state == endorser_state[i] &                   # 3
        endorsements$endorsee       != endorsee[i] &
        endorsements$e_date        >= r_date[i]))
  )

cat("\n=== Withdrawals (", nrow(withdrawals), ") ===\n", sep = "")
print(count(withdrawal_summary, earlier_same, later_other))
cat("earlier_same = FALSE: no earlier endorsement of that candidate by that",
    "endorser in Source 2 (check by name spelling).\n")
cat("later_other = TRUE: a later endorsement of another candidate (a switch).\n")
cat("\nWithdrawals with no earlier endorsement (first 20):\n")
print(filter(withdrawal_summary, !earlier_same) |> head(20))

cat("\nSame endorser endorsing the same candidate more than once:\n")
print(filter(clean, record_type == "endorsement") |>
        count(contest_id, endorser, endorsee) |>
        filter(n > 1), n = 30)
}
# ---- Report and write ------------------------------------------------------------
cat("\nRows per contest and record_type:\n")
print(count(clean, contest_id, record_type) |>
        pivot_wider(names_from = record_type, values_from = n,
                    values_fill = 0), n = Inf)
cat("\nStates set to NA:", sum(is.na(clean$endorser_state)), "\n")

dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
write_csv(clean, out_path, na = "")
cat("\nWritten:", out_path, "(", nrow(clean), "rows )\n")