# =============================================================================
# match_source4_ballotpedia.R
#
# Purpose: Give every corrected Source 4 (Ballotpedia) row an
#          endorser_id and endorser_type from the officeholder roster, using
#          match_to_roster() (scripts/functions/match_to_roster.R), which
#          describes the matching rules and the review file.
#
# Input:  data/06_corrected/source4_ballotpedia_corrected.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/unattributed_endorsers.csv
#         data/lookups/reference/candidates.csv
#         data/lookups/crosswalks/nicknames.csv
#         data/lookups/crosswalks/match_source4_ballotpedia_review.csv
#         (written by match_to_roster() and edited in Excel)
#         data/lookups/crosswalks/match_*_review.csv of the other sources
#         and scope_source4_identity_review.csv (their decisions fill in
#         lines that have none)
# Output: data/07_matched/source4_ballotpedia_matched.csv
# =============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")
source("scripts/functions/endorser_key.R")
source("scripts/functions/roster_match.R")
source("scripts/functions/match_to_roster.R")

in_path     <- file.path(dir_corrected, "source4_ballotpedia_corrected.csv")
review_path <- file.path(dir_crosswalk, "match_source4_ballotpedia_review.csv")
out_path    <- file.path(dir_matched, "source4_ballotpedia_matched.csv")

dir.create(dir_matched, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
corrected <- read_text(in_path)
stopifnot(nrow(corrected) == 2352)

roster       <- read_text(file.path(dir_reference, "officeholders.csv"))
unattributed <- read_text(file.path(dir_reference, "unattributed_endorsers.csv"))
nicknames    <- read_text(file.path(dir_crosswalk, "nicknames.csv"))
candidates   <- read_text(file.path(dir_reference, "candidates.csv"))

# Office named in Source 4's descriptions ("U.S. Representative", "U.S. Rep.",
# "U.S. Senator", "U.S. Sen.", "Governor", "Gov.", "Iowa Gov.", "Indiana
# Governor"); most rows have no description
desc_office <- function(d) {
  case_when(str_detect(d, "Gov")              ~ "governor",
            str_detect(d, "^U\\.S\\. Sen")     ~ "us_senator",
            str_detect(d, "^U\\.S\\. Rep")     ~ "us_representative")
}

# ---- Match ------------------------------------------------------------------
# Undated rows: use the date read from a tweet or a dated URL in the evidence
# link (src_link_date, from the scope stage) for matching only; the date
# column is not changed. Wayback capture dates are not used: they only bound
# the endorsement date from above.
match_date <- if_else(is.na(corrected$date) &
                        corrected$src_link_date_type %in% c("tweet", "url"),
                      corrected$src_link_date, corrected$date)

# Identity decisions made at the scope stage are reused like the other
# sources' review decisions
scope_review_path <- file.path(dir_crosswalk, "scope_source4_identity_review.csv")

matched <- match_to_roster(corrected, review_path, roster, nicknames,
                           unattributed, desc_office, candidates,
                           match_date = match_date,
                           extra_review_paths = scope_review_path)

# ---- Write ------------------------------------------------------------------
write_csv(matched, out_path, na = "")
