# ==============================================================================
# standardize_state()
#
# Translate state values as written in a source to two-letter postal codes,
# using the reference table data/lookups/reference/state_codes.csv.
#
#   x       character vector of state values from a source
#   codes   the state_codes table (read once by the calling script)
#
# Returns a character vector the same length as x: the postal code, or NA when
# x is blank or when the table maps the value to no single state (e.g.
# "IN, KY"; see the note column in state_codes.csv).
#
# Stops with a list of values that are not in state_codes.csv, so a new
# spelling is never converted silently. Add the value to the table (and
# re-run scripts/lookups/make_state_codes.R), then re-run the cleaning script.
#
# Usage in a cleaning script:
#   source("scripts/functions/standardize_state.R")
#   state_codes <- readr::read_csv("data/lookups/reference/state_codes.csv",
#                                  col_types = readr::cols(.default = "c"))
#   mutate(endorser_state = standardize_state(state, state_codes))
# ==============================================================================

standardize_state <- function(x, codes) {
  key <- stringr::str_to_upper(stringr::str_squish(x))
  key[key == ""] <- NA
  
  unknown <- sort(unique(key[!is.na(key) & !key %in% codes$state_raw]))
  if (length(unknown) > 0) {
    stop("State values not in data/lookups/reference/state_codes.csv:\n  ",
         paste(unknown, collapse = "\n  "),
         "\nAdd them to the table, then re-run.", call. = FALSE)
  }
  
  codes$state_code[match(key, codes$state_raw)]
}