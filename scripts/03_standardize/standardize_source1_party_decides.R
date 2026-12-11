# =============================================================================
# standardize_source1_party_decides.R
#
# Purpose: Standardize Source 1 (Cohen, Karol, Noel, and Zaller, The Party Decides)
#           into the final-schema columns (docs/final_schema.md)
#
# Input: data/00_raw/party_decides/endorsement_data.xls, sheet "1980-2004"
#       data/lookups/crosswalks/candidate_names.csv (standard candidate names)
# Output: data/04_standardized/source1_party_decides_standardized.csv
#
# One row per endorsement (7,325 rows; 10 contests, 1980D-2004D)
#
# What this script does:
#   - Reads every column as text, so nothing is converted by guesswork.
#   - Prints an exploration of the raw data (missing values per column, text
#     dates, non-numeric values, odd states, ...). Set explore = FALSE to skip.
#   - Converts the source's missing-value codes (" ", "unknown", text dates)
#     to NA.
#   - Parsed DATE (date the endorsement was reported, per the codebook). 
#   - Standardizes endorsee to the full name in candidate_names.csv.
#   - Recodes states to postal codes; rows listing several states get NA.
#   - Keeps Weight as `weight` (not Adjusted weight); see final_schema.md
#
# Left NA here and filled in after merging:
#   endorsement_id, endorser_id, endorser_type, weight_category, post_primary,
#   previous_endorsee, also_in_sources.
#
# Source-specific columns kept for later steps are prefixed src_.
# The "Extra variables" sheet (undocumented) is not used.
# =============================================================================

library(readxl)
library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")

in_path  <- file.path(dir_raw, "party_decides", "endorsement_data.xls")
out_path <- file.path(dir_standardized, "source1_party_decides_standardized.csv")

explore <- TRUE   # FALSE skips the exploration printout below

valid_states <- c(state.abb, "DC", "PR", "GU", "VI", "AS", "MP")

# ------- Read ----------------------------------------------------------------
raw_all <- read_excel(in_path, sheet = "1980-2004", col_types = "text")
raw <- filter(raw_all, !is.na(Contest))   # drops trailing blank rows

stopifnot(nrow(raw) == 7325,
        !any(duplicated(raw$`Endorsement number`)))

# ------ Explore the raw data -------------------------------------------------
# Printout only: nothing here changes the data. It documents what the cleaning
# steps below have to handle, and it shows if the raw file ever changes.
# Patterns used below:
is_blank_like <- function(x) !is.na(x) & str_trim(x) == ""    #" ", "  "
has_edge_ws <- function(x) !is.na(x) & x != str_trim(x) & str_trim(x) != ""
is_number <- function(x) str_detect(str_trim(x), "^-?\\d*\\.?\\d+(e-?\\d+)?$")
is_date_value <- function(x) str_detect(x, "^\\d+(\\.\\d+)?$|^\\d{4}-\\d{2}-\\d{2}")

if (explore) {
  cat("\n=== 1. Size ===\n")
  cat("Rows read:", nrow(raw_all), "| blank trailing rows dropped:",
      nrow(raw_all) - nrow(raw), "| rows kept:", nrow(raw),
      "| columns:", ncol(raw), "\n")
  
  cat("\n=== 2. Missing and blank-like values per column ===\n")
  cat("n_na: empty cells; n_blank_like: cells holding only spaces;",
      "n_edge_space: values with leading/trailing spaces\n")
  col_summary <- tibble(
    column       = names(raw),
    n_na         = vapply(raw, \(x) sum(is.na(x)), integer(1)),
    n_blank_like = vapply(raw, \(x) sum(is_blank_like(x)), integer(1)),
    n_edge_space = vapply(raw, \(x) sum(has_edge_ws(x)), integer(1)),
    n_distinct   = vapply(raw, \(x) n_distinct(x, na.rm = TRUE), integer(1))
  ) |>
    mutate(pct_missing = round(100 * (n_na + n_blank_like) / nrow(raw), 1))
  print(col_summary, n = Inf)
  
  cat("\n=== 3. Rows per contest ===\n")
  print(count(raw, Contest), n = Inf)
  
  cat("\n=== 4. DATE values that are not dates ===\n")
  print(filter(raw, !is_date_value(DATE) | is.na(DATE)) |>
          count(DATE, sort = TRUE), n = Inf)
  
  cat("\n=== 5. Non-numeric values in numeric columns ===\n")
  cat("(columns where most values are numbers)\n")
  numeric_cols <- names(raw)[vapply(raw, \(x) isTRUE(mean(is_number(x), na.rm = TRUE) > 0.9),
                                    logical(1))]
  for (col in setdiff(numeric_cols, "DATE")) {
    odd <- raw[[col]][!is.na(raw[[col]]) & !is_number(raw[[col]])]
    if (length(odd) > 0) {
      cat("\n", col, ":\n", sep = "")
      print(table(paste0("'", odd, "'")))           # quotes show spaces
    }
  }
  
  cat("\n=== 6. State values that are not postal codes (as written) ===\n")
  print(filter(raw, !is.na(State), !State %in% valid_states) |>
          count(State = paste0("'", State, "'"), sort = TRUE), n = Inf)
  
  cat("\n=== 7. Weight ===\n")
  print(count(raw, Weight))
  
  cat("\n=== 8. Endorsee spellings per contest ===\n")
  print(raw |> distinct(Contest, Endorsee) |> count(Contest, name = "n_spellings"),
        n = Inf)
  cat("Spellings with leading/trailing spaces:",
      sum(has_edge_ws(unique(raw$Endorsee))), "\n")
  
  cat("\n=== 9. Possible withdrawals ===\n")
  cat("Negative Count values:",
      sum(suppressWarnings(as.numeric(raw$Count)) < 0, na.rm = TRUE), "\n")
  cat("Descriptions mentioning withdraw/retract/switch/rescind:",
      sum(str_detect(raw$Description, regex("withdr|retract|switch|rescind",
                                            ignore_case = TRUE)), na.rm = TRUE),
      "\n")
}

# Blank-like values: "" or only spaces -> NA. Applied to every column.
blank_to_na <- function(x) {
  x <- str_squish(x)
  if_else(x == "", NA_character_, x)
}
s1 <- raw |> mutate(across(everything(), blank_to_na))

# ---- Dates ----------------------------------------------------------------------
# Excel stores dates as day counts. With col_types = "text", readxl returns
# that count as a string (e.g. "28900" = 1979-02-14). This file uses the
# 1900 date system (origin 1899-12-30). Strings already in YYYY-MM-DD form are
# also accepted. Anything else is a text date and becomes NA.
parse_s1_date <- function(x) {
  serial <- str_detect(x, "^\\d+(\\.\\d+)?$") %in% TRUE
  iso    <- str_detect(x, "^\\d{4}-\\d{2}-\\d{2}") %in% TRUE
  out <- rep(as.Date(NA), length(x))
  out[serial] <- as.Date(floor(as.numeric(x[serial])), origin = "1899-12-30")
  out[iso]    <- as.Date(str_sub(x[iso], 1, 10))
  out
}

# ---- States ---------------------------------------------------------------------
# Source codes that are not postal codes. Values naming several states
# ("IN, KY"; "NJ, PA, DE, MD") get NA, as in the review protocol.
state_recode <- c(AMSAM = "AS", GUAM = "GU", NMI = "MP")

# ---- Standard candidate names ----------------------------------------------------
cand_names <- read_csv(file.path(dir_crosswalk, "candidate_names.csv"),
                       col_types = cols(.default = "c")) |>
  select(contest_id, endorsee_raw, candidate)

# ---- Build final-schema columns -------------------------------------------------
clean <- s1 |>
  transmute(
    endorsement_id       = NA_integer_,
    contest_id           = Contest,
    year                 = as.integer(str_sub(Contest, 1, 4)),
    party                = str_sub(Contest, 5, 5),
    endorser             = Endorser,
    endorser_id          = NA_character_,
    endorser_description = Description,
    endorser_type        = NA_character_,
    endorser_state       = recode(str_to_upper(State), !!!state_recode),
    district             = NA_real_,              # not in Source 1
    date                 = parse_s1_date(DATE),
    # As in the source: the text for text dates; a real date (stored by Excel
    # as a day count) written as YYYY-MM-DD.
    date_raw             = if_else(is.na(date), DATE, format(date, "%Y-%m-%d")),
    post_primary         = NA,
    weight               = as.numeric(Weight),
    weight_category      = NA_character_,
    record_type          = "endorsement",         # no withdrawals in Source 1
    previous_endorsee    = NA_character_,
    source_dataset       = "Cohen et al. 2008",
    also_in_sources      = NA_character_,
    endorsement_evidence = NA_character_,         # Source 1 gives no citations
    # Supplementary fields
    count                  = suppressWarnings(as.numeric(Count)),  # "unknown" -> NA
    endorser_region        = Region,
    endorser_ideology      = as.numeric(`Endorser's ideology`),
    ideological_distance   = as.numeric(`Ideological distance`),
    home_state_endorsement = case_when(`Home state endorsement` == "1" ~ TRUE,
                                       `Home state endorsement` == "0" ~ FALSE),
    # Source-specific columns for later steps
    src_endorsement_number = `Endorsement number`,
    src_endorser_number    = `Endorser number`,
    src_endorsee_raw       = Endorsee,
    src_state_raw          = State,
    src_supplemental_search = `Supplemental search`,
    src_nominee            = Nominee
  ) |>
  mutate(
    endorser_state = if_else(str_detect(endorser_state, ","), NA_character_,
                             endorser_state),
    date_precision = if_else(is.na(date), "none", "day"),
    .after = date
  ) |>
  left_join(cand_names, by = c("contest_id", "src_endorsee_raw" = "endorsee_raw")) |>
  mutate(endorsee = candidate, .after = party) |>
  select(-candidate)

# ---- Checks -----------------------------------------------------------------------
problems <- list(
  "endorsee not in candidate_names.csv" =
    filter(clean, is.na(endorsee)) |> distinct(contest_id, src_endorsee_raw),
  "state is not a postal code" =
    filter(clean, !is.na(endorser_state), !endorser_state %in% valid_states) |>
    distinct(src_state_raw, endorser_state),
  "weight missing or outside 0.1-0.9" =
    filter(clean, is.na(weight) | weight < 0.1 | weight > 0.9) |>
    select(src_endorsement_number, weight),
  # Endorsements should be reported in the 3 years before the election year
  # or the election year itself.
  "date outside the contest's window" =
    filter(clean, !is.na(date),
           as.integer(format(date, "%Y")) < year - 3 |
             as.integer(format(date, "%Y")) > year) |>
    select(src_endorsement_number, contest_id, date, date_raw)
)
problems <- problems[vapply(problems, nrow, integer(1)) > 0]
if (length(problems) > 0) {
  for (p in names(problems)) {
    cat("\nProblem:", p, "\n"); print(problems[[p]], n = Inf)
  }
  stop("Fix the problems above before writing the output.", call. = FALSE)
}

# ---- Report and write --------------------------------------------------------
cat("\nRows per contest:\n");       print(count(clean, contest_id), n = Inf)
cat("\ndate_precision:\n");         print(count(clean, date_precision))
cat("\nText dates set to NA:\n")
print(filter(clean, date_precision == "none") |>
        count(date_raw, sort = TRUE), n = Inf)
cat("\nStates set to NA from multi-state values:\n")
print(filter(clean, is.na(endorser_state), !is.na(src_state_raw)) |>
        select(src_endorsement_number, endorser, src_state_raw), n = Inf)

dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
write_csv(clean, out_path, na = "")
cat("\nWritten:", out_path, "(", nrow(clean), "rows )\n")