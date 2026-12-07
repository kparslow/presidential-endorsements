# ============================================================================
# Build the candidate-name lookup: data/lookups/crosswalks/candidate_names.csv
#
# One row per contest x spelling of a candidate's name, as written in any
# source. The `candidate` column is filled by hand in Excel with one standard
# full name per person (e.g. "Bush" in 1980R -> "George H. W. Bush"; "Bush"
# in 2000R -> "George W. Bush"). The key is contest_id + endorsee_raw, because
# the same spelling can mean different people in different contests.
#
# Sources read:
#   - Source 1: data/00_raw/party_decides/endorsement_data.xls (columns Contest, Endorsee)
# - Source 2: data/00_raw/fivethirtyeight/prez_primary_endorsements_1972-2012.xlsx, sheet
#     "Raw data" (columns contest, endorsee). Not in the public repo; skipped
#     with a message if absent.
#   - Sources 3 and 4: the review copies (data/02_review/<source>/), so that
#     edits and added rows from manual review are included. Rows marked
#     review_action = "drop" are left out.
#
# Safe to re-run: standard names already entered in candidate_names.csv are
# kept. New spellings are added with a blank `candidate`; spellings no longer
# found in any source are listed in the Console and removed.
#
# Only D and R contests are kept (see Scope in docs/final_schema.md).
# ============================================================================

library(readxl)
library(readr)
library(dplyr)
library(purrr)
library(stringr)

source("scripts/functions/paths.R")

out_path <- file.path(dir_crosswalk, "candidate_names.csv")
s1_path  <- file.path(dir_raw, "party_decides", "endorsement_data.xls")
s2_path  <- file.path(dir_raw, "fivethirtyeight", "prez_primary_endorsements_1972-2012.xlsx")

dir.create(dir_crosswalk, recursive = TRUE, showWarnings = FALSE)

# Standardize the three columns every source contributes.
tidy_spellings <- function(df, source) {
  df |>
    mutate(contest_id   = str_squish(contest_id),
           endorsee_raw = str_squish(endorsee_raw),
           source       = source) |>
    filter(!is.na(contest_id), !is.na(endorsee_raw),
           contest_id != "", endorsee_raw != "")
}

# ---- Source 1 ---------------------------------------------------------------
s1 <- read_excel(s1_path, sheet = 1, col_types = "text") |>
  select(contest_id = Contest, endorsee_raw = Endorsee) |>
  tidy_spellings("Source 1")

# ---- Source 2 (local only) --------------------------------------------------
if (file.exists(s2_path)) {
  s2 <- read_excel(s2_path, sheet = "Raw data", col_types = "text") |>
    select(contest_id = contest, endorsee_raw = endorsee) |>
    mutate(contest_id = str_to_upper(contest_id)) |>   # e.g. "2008d" -> "2008D"
    tidy_spellings("Source 2")
} else {
  message("Source 2 file not found; its spellings are skipped. ",
          "Re-run on the computer that has the file.")
  s2 <- NULL
}

# ---- Sources 3 and 4: review copies -----------------------------------------
review_files <- list.files(dir_review, pattern = "_review\\.xlsx$",
                           recursive = TRUE, full.names = TRUE)

s34 <- map_dfr(review_files, function(f) {
  read_excel(f, col_types = "text") |>
    filter(!review_action %in% "drop") |>
    select(contest_id, endorsee_raw = endorsee) |>
    tidy_spellings(str_remove(basename(f), "_review\\.xlsx$"))
})

# ---- One row per contest x spelling -----------------------------------------
spellings <- bind_rows(s1, s2, s34) |>
  filter(str_detect(contest_id, "^\\d{4}[DR]$")) |>
  group_by(contest_id, endorsee_raw) |>
  summarise(n_rows  = n(),
            sources = paste(sort(unique(source)), collapse = "; "),
            .groups = "drop")

# ---- Keep standard names already entered ------------------------------------
if (file.exists(out_path)) {
  old <- read_csv(out_path, col_types = cols(.default = "c"))
  
  gone <- anti_join(old, spellings, by = c("contest_id", "endorsee_raw"))
  if (nrow(gone) > 0) {
    message(nrow(gone), " spelling(s) no longer found in any source; removed:")
    print(select(gone, contest_id, endorsee_raw, candidate), n = Inf)
  }
  
  spellings <- left_join(spellings,
                         select(old, contest_id, endorsee_raw, candidate),
                         by = c("contest_id", "endorsee_raw"))
} else {
  spellings$candidate <- NA_character_
}

spellings <- spellings |>
  select(contest_id, endorsee_raw, candidate, n_rows, sources) |>
  arrange(contest_id, endorsee_raw)

# ---- Checks and report ------------------------------------------------------
stopifnot(!any(duplicated(spellings[c("contest_id", "endorsee_raw")])))

cat("\nSpellings per contest:\n")
print(count(spellings, contest_id), n = Inf)
cat("\nSpellings still without a standard name:",
    sum(is.na(spellings$candidate)), "of", nrow(spellings), "\n")

write_csv(spellings, out_path, na = "")
cat("Written:", out_path, "\n")