# =============================================================================
# match_source3_dia.R
#
# Purpose: Give every corrected Source 3 (Democracy in Action) row an
#          endorser_id and endorser_type from the officeholder roster, using
#          match_to_roster() (scripts/functions/match_to_roster.R), which
#          describes the matching rules and the review file.
#
# Input:  data/06_corrected/source3_dia_corrected.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/unattributed_endorsers.csv
#         data/lookups/reference/candidates.csv
#         data/lookups/crosswalks/nicknames.csv
#         data/lookups/crosswalks/match_source3_dia_review.csv
#         (written by match_to_roster() and edited in Excel)
#         data/lookups/crosswalks/match_*_review.csv of the other sources
#         (their decisions fill in lines that have none)
# Output: data/07_matched/source3_dia_matched.csv
# =============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")
source("scripts/functions/endorser_key.R")
source("scripts/functions/roster_match.R")
source("scripts/functions/match_to_roster.R")

in_path     <- file.path(dir_corrected, "source3_dia_corrected.csv")
review_path <- file.path(dir_crosswalk, "match_source3_dia_review.csv")
out_path    <- file.path(dir_matched, "source3_dia_matched.csv")

dir.create(dir_matched, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
corrected <- read_text(in_path)
stopifnot(nrow(corrected) == 754)

roster       <- read_text(file.path(dir_reference, "officeholders.csv"))
unattributed <- read_text(file.path(dir_reference, "unattributed_endorsers.csv"))
nicknames    <- read_text(file.path(dir_crosswalk, "nicknames.csv"))
candidates   <- read_text(file.path(dir_reference, "candidates.csv"))

# Office named in Source 3's descriptions: "Governor", "U.S. Senator",
# "U.S. Representative" or "Delegate to Congress"
desc_office <- function(d) {
  case_when(d == "Governor"            ~ "governor",
            d == "U.S. Senator"        ~ "us_senator",
            d %in% c("U.S. Representative", "Delegate to Congress") ~
              "us_representative")
}

# ---- Match ------------------------------------------------------------------
matched <- match_to_roster(corrected, review_path, roster, nicknames,
                           unattributed, desc_office, candidates)

# ---- Write ------------------------------------------------------------------
write_csv(matched, out_path, na = "")
