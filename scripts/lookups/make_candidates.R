# ============================================================================
# Build the candidate reference table: data/lookups/reference/candidates.csv
#
# One row per candidate x contest (key: contest_id + candidate). Rows come
# from the standard names entered in data/lookups/crosswalks/candidate_names.csv; the
# other columns are researched and entered by hand in Excel:
#
#   declared     TRUE if the person formally entered the race; FALSE if
#                sources record endorsements of someone who never ran
#   entry_date   date of formal announcement of candidacy (YYYY-MM-DD)
#   exit_date    date the candidate withdrew or suspended the campaign
#                (YYYY-MM-DD); blank for the nominee
#   home_state   two-letter postal code of the state the candidate
#                represented or lived in during the campaign
#   date_source  citation or URL for the dates
#   notes        anything a user of the table should know
#
# The definitions are recorded in the Reference Tables section of
# docs/final_schema.md.
#
# Safe to re-run: rows and values already entered are kept; new candidates
# from candidate_names.csv are added as blank rows. Dates that Excel has
# rewritten as m/d/yyyy are converted back to YYYY-MM-DD. The checks at the
# end report problems in the values entered so far.
# ============================================================================

library(readr)
library(dplyr)
library(lubridate)

source("scripts/functions/paths.R")

names_path <- file.path(dir_crosswalk, "candidate_names.csv")
out_path   <- file.path(dir_reference, "candidates.csv")

fields <- c("declared", "entry_date", "exit_date", "home_state",
            "date_source", "notes")

# ---- Candidate x contest rows from the name lookup --------------------------
cn <- read_csv(names_path, col_types = cols(.default = "c"))

unnamed <- filter(cn, is.na(candidate))
if (nrow(unnamed) > 0) {
  message(nrow(unnamed), " spelling(s) in candidate_names.csv have no ",
          "standard name yet and are left out:")
  print(select(unnamed, contest_id, endorsee_raw), n = Inf)
}

cands <- cn |>
  filter(!is.na(candidate)) |>
  distinct(contest_id, candidate)

# ---- Keep values already entered ---------------------------------------------
if (file.exists(out_path)) {
  old <- read_csv(out_path, col_types = cols(.default = "c"))
  
  orphaned <- anti_join(old, cands, by = c("contest_id", "candidate"))
  if (nrow(orphaned) > 0) {
    message(nrow(orphaned), " row(s) in candidates.csv no longer match a ",
            "standard name in candidate_names.csv (kept; check the spelling):")
    print(select(orphaned, contest_id, candidate), n = Inf)
  }
  
  cands <- full_join(cands, old, by = c("contest_id", "candidate"))
}
for (f in fields) if (!f %in% names(cands)) cands[[f]] <- NA_character_

# ---- Undo Excel's date reformatting -----------------------------------------
# Excel shows 2007-01-20 as 1/20/2007 and saves it that way. Accept both
# forms and write YYYY-MM-DD.
to_iso <- function(x) {
  # before
  d <- suppressWarnings(as_date(parse_date_time(x, orders = c("Ymd", "mdY"))))
  
  # after
  d <- suppressWarnings(as_date(parse_date_time(x, orders = c("Ymd", "mdY", "mdy"))))
  ifelse(is.na(x) | x == "", NA_character_,
         ifelse(is.na(d), x, format(d, "%Y-%m-%d")))   # unparseable: left as is
}
cands <- cands |>
  mutate(across(c(entry_date, exit_date), to_iso),
         declared   = toupper(declared),
         home_state = toupper(home_state)) |>
  select(contest_id, candidate, all_of(fields)) |>
  arrange(contest_id, candidate)

# ---- Checks on the values entered so far ------------------------------------
valid_states <- c(state.abb, "DC", "PR", "GU", "VI", "AS", "MP")
entry <- suppressWarnings(as_date(cands$entry_date))
exit  <- suppressWarnings(as_date(cands$exit_date))

problems <- cands |>
  mutate(problem = case_when(
    !is.na(declared) & !declared %in% c("TRUE", "FALSE")
    ~ "declared is not TRUE or FALSE",
    !is.na(entry_date) & is.na(entry)  ~ "entry_date is not a date",
    !is.na(exit_date)  & is.na(exit)   ~ "exit_date is not a date",
    !is.na(entry) & !is.na(exit) & exit < entry
    ~ "exit_date is before entry_date",
    declared %in% "FALSE" & !is.na(entry_date)
    ~ "entry_date given for a candidate who never declared",
    !is.na(home_state) & !home_state %in% valid_states
    ~ "home_state is not a postal code",
    !is.na(entry_date) & is.na(date_source)
    ~ "date has no date_source",
    TRUE ~ NA_character_)) |>
  filter(!is.na(problem))

stopifnot(!any(duplicated(cands[c("contest_id", "candidate")])))

cat("\nCandidates per contest:\n")
print(count(cands, contest_id), n = Inf)
cat("\nRows with all of declared, home_state and (if declared) entry_date filled:",
    sum(!is.na(cands$declared) & !is.na(cands$home_state) &
          (cands$declared %in% "FALSE" | !is.na(cands$entry_date))),
    "of", nrow(cands), "\n")
if (nrow(problems) > 0) {
  cat("\nProblems to fix:\n")
  print(select(problems, contest_id, candidate, problem), n = Inf)
} else {
  cat("No problems found in the values entered so far.\n")
}

write_csv(cands, out_path, na = "")
cat("Written:", out_path, "\n")