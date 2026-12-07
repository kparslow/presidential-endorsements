# ============================================================================
# Build and check the state-code reference table: data/lookups/reference/state_codes.csv
#
# A reference table, independent of the endorsement sources: it says what
# each state value means, and the cleaning scripts check every source's
# states against it. A value not in the table stops the cleaning script, so
# a new spelling is never converted silently; add it here first.
#
# Columns:
#   state_raw   a way a state is written (upper case), e.g. "IL", "GUAM",
#               "USVI"; the key
#   state_code  two-letter postal code. BLANK when the value does not name one
#               state (several states, or not a state); cleaning then gives NA.
#               Every blank needs a note.
#   state_name  name of the state or territory for state_code (filled by this
#               script from state_code; blank when state_code is blank)
#   note        why a variant maps to its code, or why the code is blank
#
# The 56 postal codes (50 states, DC, PR, GU, VI, AS, MP) are written by this
# script, each mapped to itself. Other variants are added by hand in Excel:
# a new row with state_raw, state_code and note; leave state_name blank and
# re-run this script to fill it.
#
# Safe to re-run: rows added by hand are kept; the 56 postal-code rows and
# all state_name values are rewritten from the list below.
# ============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")

out_path <- file.path(dir_reference, "state_codes.csv")

# ---- The 56 postal codes and their names --------------------------------------
# state.abb and state.name come with R (the 50 states, alphabetical by name).
postal <- tibble(
  state_code = c(state.abb, "DC", "PR", "GU", "VI", "AS", "MP"),
  state_name = c(state.name, "District of Columbia", "Puerto Rico", "Guam",
                 "U.S. Virgin Islands", "American Samoa",
                 "Northern Mariana Islands")
)
base_rows <- transmute(postal, state_raw = state_code, state_code,
                       note = "postal code")

# ---- Keep variants added by hand -----------------------------------------------
if (file.exists(out_path)) {
  variants <- read_csv(out_path, col_types = cols(.default = "c")) |>
    mutate(state_raw  = str_to_upper(str_squish(state_raw)),
           state_code = str_to_upper(str_squish(state_code))) |>
    filter(!state_raw %in% postal$state_code) |>
    select(state_raw, state_code, note)
} else {
  variants <- tibble(state_raw = character(), state_code = character(),
                     note = character())
}

codes <- bind_rows(base_rows, variants) |>
  left_join(postal, by = "state_code") |>           # fills state_name
  select(state_raw, state_code, state_name, note) |>
  arrange(state_code, state_raw != state_code, state_raw)  # code, then its variants

# ---- Checks --------------------------------------------------------------------
problems <- list(
  "state_raw listed more than once" =
    filter(codes, state_raw %in% state_raw[duplicated(state_raw)]),
  "state_code is not a postal code" =
    filter(codes, !is.na(state_code), !state_code %in% postal$state_code),
  "blank state_code without a note" =
    filter(codes, is.na(state_code), is.na(note))
)
problems <- problems[vapply(problems, nrow, integer(1)) > 0]
if (length(problems) > 0) {
  for (p in names(problems)) {
    cat("\nProblem:", p, "\n"); print(problems[[p]], n = Inf)
  }
  stop("Fix the rows above in state_codes.csv, then re-run.", call. = FALSE)
}

# ---- Report and write -------------------------------------------------------------
cat("\nRows:", nrow(codes), "(56 postal codes +", nrow(variants), "variants )\n")
if (nrow(variants) > 0) {
  cat("\nVariants:\n")
  print(filter(codes, !state_raw %in% postal$state_code), n = Inf)
}

write_csv(codes, out_path, na = "")
cat("Written:", out_path, "\n")