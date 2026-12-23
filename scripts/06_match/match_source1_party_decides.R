# =============================================================================
# match_source1_party_decides.R
#
# Purpose: Give every corrected Source 1 (Cohen et al. 2008, The Party
#          Decides) row an endorser_id and endorser_type from the officeholder
#          roster, using match_to_roster() (scripts/functions/match_to_roster.R),
#          which describes the matching rules and the review file.
#
# Input:  data/06_corrected/source1_party_decides_corrected.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/unattributed_endorsers.csv
#         data/lookups/reference/candidates.csv
#         data/lookups/crosswalks/nicknames.csv
#         data/lookups/crosswalks/match_source1_party_decides_review.csv
#         (written by match_to_roster() and edited in Excel)
#         data/lookups/crosswalks/match_*_review.csv of the other sources
#         (their decisions fill in lines that have none)
# Output: data/07_matched/source1_party_decides_matched.csv
# =============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")
source("scripts/functions/endorser_key.R")
source("scripts/functions/roster_match.R")
source("scripts/functions/match_to_roster.R")

in_path     <- file.path(dir_corrected, "source1_party_decides_corrected.csv")
review_path <- file.path(dir_crosswalk, "match_source1_party_decides_review.csv")
out_path    <- file.path(dir_matched, "source1_party_decides_matched.csv")

dir.create(dir_matched, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
corrected <- read_text(in_path)
stopifnot(nrow(corrected) == 1373)

roster       <- read_text(file.path(dir_reference, "officeholders.csv"))
unattributed <- read_text(file.path(dir_reference, "unattributed_endorsers.csv"))
nicknames    <- read_text(file.path(dir_crosswalk, "nicknames.csv"))
candidates   <- read_text(file.path(dir_reference, "candidates.csv"))

# Office named in Source 1's descriptions ("U.S. rep.", "U.S. Senator, chair
# DLC", "Governor, former U.S. rep.", "Non-voting delegate to Congress")
desc_office <- function(d) {
  case_when(str_detect(d, "^Governor") ~ "governor",
            str_detect(d, "^U\\.S\\. Senator") ~ "us_senator",
            str_detect(d, "^U\\.S\\. rep|[Dd]elegate to Congress") ~ "us_representative")
}

# ---- Match ------------------------------------------------------------------
matched <- match_to_roster(corrected, review_path, roster, nicknames,
                           unattributed, desc_office, candidates)

# ---- Write ------------------------------------------------------------------
write_csv(matched, out_path, na = "")
