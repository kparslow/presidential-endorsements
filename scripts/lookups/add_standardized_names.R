# =============================================================================
# add_standardized_names.R
#
# Purpose: Add standardized_name, the name each officeholder is known by
#          (e.g. "Newt Gingrich", not "Newton Leroy Gingrich"), to the
#          officeholder roster. The name is the same on every row of a person.
#
# Input:  data/lookups/reference/officeholders.csv
#         data/lookups/crosswalks/standardized_names.csv
#           one row per endorser_id: standardized_name and basis
#           "wikipedia_title"  members of Congress: the title of their
#                              Wikipedia article, as recorded by the
#                              unitedstates/congress-legislators project
#                              (id.wikipedia; commit feb08e19, the roster's
#                              source), without disambiguators such as
#                              "(American politician)"
#           "governor_list"    governors who never served in Congress: the
#                              name on Wikipedia's list of governors of the
#                              state (the roster's full_name), which is the
#                              article title
#           Accents are kept. A suffix (Jr., Sr., III) is kept where the name
#           uses it, so a father and son with the same name stay apart
#           ("Harold Ford Sr.", "Harold Ford Jr."); a son known by another
#           name has none ("Al Gore", son of "Albert Gore Sr.").
#           Edit a name in that file (RStudio text editor) and re-run.
# Output: data/lookups/reference/officeholders.csv, with standardized_name
#         after full_name (replaced if already there)
# =============================================================================

library(readr)
library(dplyr)

source("scripts/functions/paths.R")

roster_path <- file.path(dir_reference, "officeholders.csv")
names_path  <- file.path(dir_crosswalk, "standardized_names.csv")

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

roster <- read_text(roster_path)
std    <- read_text(names_path)

# One name per person, for every person in the roster and no one else
stopifnot(!anyDuplicated(std$endorser_id),
          setequal(std$endorser_id, roster$endorser_id),
          !anyNA(std$standardized_name),
          all(std$basis %in% c("wikipedia_title", "governor_list", "manual")))

out <- roster |>
  select(-any_of("standardized_name")) |>
  left_join(select(std, endorser_id, standardized_name), by = "endorser_id") |>
  relocate(standardized_name, .after = full_name)
stopifnot(nrow(out) == nrow(roster))

cat("People:", n_distinct(out$endorser_id),
    "| name differs from full_name:",
    n_distinct(out$endorser_id[out$standardized_name != out$full_name]), "\n")

# The roster file uses Windows line endings; keep them so Git shows only the
# lines that change
write_csv(out, roster_path, na = "", eol = "\r\n")
