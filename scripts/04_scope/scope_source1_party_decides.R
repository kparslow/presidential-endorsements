# =============================================================================
# scope_source1_party_decides.R
#
# Purpose: Keep the Source 1 rows whose endorser is in scope for version 1: a
#          sitting governor (states and territories), U.S. senator, U.S.
#          representative or non-voting delegate to Congress.
#
# Input:  data/04_standardized/source1_party_decides_standardized.csv
#         data/lookups/crosswalks/scope_source1_review.csv (review decisions;
#         written by this script, edited in Excel)
#         data/lookups/crosswalks/scope_overrides.csv (see Overrides below)
# Output: data/05_scoped/source1_party_decides_scoped.csv   (in-scope rows)
#         data/05_scoped/source1_party_decides_excluded.csv (out and review
#         rows, with scope_status)
#
# Rule (endorser_description + Appendix B weight):
#   1. endorser_description is split at commas and semicolons into roles:
#      "Governor, former U.S. rep." -> "governor", "former u.s. rep."
#   2. A role names a current in-scope office if it starts with "Governor",
#      "U.S. Senator", "U.S. rep."/"U.S. Representative" or "Non-voting"/
#      "U.S." delegate to Congress (plurals included, for group rows). Roles
#      starting "Former", "State", "Lieutenant", ... do not.
#   3. Party Decides took weight from Appendix B, where former holders of an
#      office get a lower weight than current holders. Current weights:
#      delegate 0.2, U.S. representative 0.4 (House leader 0.6), senator 0.6
#      (Senate leader 0.8), governor 0.8. A row is "in" if it names a current
#      in-scope office and its weight is at least the lowest current weight
#      among the offices it names.
#   4. "review": an in-scope office is named but the weight is lower (the
#      weight points to a former office), or no in-scope office is named but
#      the weight is 0.6 or 0.8 (an in-scope leadership category may be
#      behind it).
#   5. Everything else is "out".
#
# Review: review rows are written to scope_source1_review.csv. Open it in
# Excel, enter "in" or "out" in scope_decision, save as CSV, re-run this
# script. Decisions already entered are never overwritten. Rows that the rule
# no longer flags stay in the file and are listed in the Console.
#
# Overrides: data/lookups/crosswalks/scope_overrides.csv (source_row_key,
# scope_decision "in"/"out", reason) is applied after every rule and review
# decision, for rows the rules classify wrongly (e.g. a description naming an
# earlier office). Edit it in the RStudio text editor and re-run.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)
library(purrr)
library(tibble)

source("scripts/functions/paths.R")

in_path       <- file.path(dir_standardized, "source1_party_decides_standardized.csv")
review_path   <- file.path(dir_crosswalk, "scope_source1_review.csv")
scoped_path   <- file.path(dir_scoped, "source1_party_decides_scoped.csv")
excluded_path <- file.path(dir_scoped, "source1_party_decides_excluded.csv")

dir.create(dir_scoped, showWarnings = FALSE)

# ---- Read -------------------------------------------------------------------
# Every column as text, and only blank cells as missing, so the scoped file
# keeps the standardized values exactly.
std <- read_csv(in_path, col_types = cols(.default = col_character()), na = "")
stopifnot(nrow(std) == 7325, !anyDuplicated(std$source_row_key))
std_names <- names(std)

# ---- Offices named in the description -------------------------------------
# pattern: matched against one role, in lower case
# current_weight: the Appendix B weight for a current holder of the office
offices <- tribble(
  ~office,             ~pattern,                                              ~current_weight,
  "delegate",          "^(non-voting|u\\.?\\s?s\\.?)\\s+delegates? to congress", 0.2,
  "us_representative", "^u\\.?\\s?s\\.?\\s+rep(s|resentatives?)?\\b",          0.4,
  "us_senator",        "^u\\.?\\s?s\\.?\\s+senators?\\b",                       0.6,
  "governor",          "^governors?\\b(?!')",                                   0.8
)

roles <- str_split(str_to_lower(std$endorser_description), "\\s*[,;]\\s*")

lowest_office_weight <- map_dbl(roles, \(r) {
  named <- map_lgl(offices$pattern, \(p) any(str_detect(r, p), na.rm = TRUE))
  if (any(named)) min(offices$current_weight[named]) else NA_real_
})

# ---- Rule -------------------------------------------------------------------
std <- std |>
  mutate(
    office_weight = lowest_office_weight,
    weight_num    = as.numeric(weight),
    scope_rule = case_when(
      !is.na(office_weight) & weight_num >= office_weight ~ "in",
      !is.na(office_weight)                               ~ "review",
      weight_num %in% c(0.6, 0.8)                         ~ "review",
      .default = "out"
    )
  )

cat("\n=== Rule results ===\n")
print(count(std, scope_rule))

# ---- Review decisions -------------------------------------------------------
review_cols <- c("source_row_key", "contest_id", "endorser", "endorser_state",
                 "endorser_description", "weight", "date", "scope_decision")

review_old <- if (file.exists(review_path)) {
  read_csv(review_path, col_types = cols(.default = col_character()), na = "")
} else {
  tibble(!!!set_names(rep(list(character()), length(review_cols)), review_cols))
}
stopifnot(all(review_old$scope_decision %in% c("in", "out", NA)))

review_now <- std |>
  filter(scope_rule == "review") |>
  select(any_of(review_cols)) |>
  left_join(select(review_old, source_row_key, scope_decision),
            by = "source_row_key")

no_longer_flagged <- anti_join(review_old, review_now, by = "source_row_key")
if (nrow(no_longer_flagged) > 0) {
  cat("\n=== Review rows the rule no longer flags (kept in the file, not applied) ===\n")
  print(no_longer_flagged, n = Inf)
}

write_excel_csv(bind_rows(review_now, no_longer_flagged), review_path, na = "")

cat("\n=== Review rows still without a decision:",
    sum(is.na(review_now$scope_decision)), "===\n")

# ---- Apply decisions --------------------------------------------------------
std <- std |>
  left_join(select(review_now, source_row_key, scope_decision),
            by = "source_row_key") |>
  mutate(scope_status = coalesce(scope_decision, scope_rule))

# ---- Overrides --------------------------------------------------------------
overrides <- read_csv(file.path(dir_crosswalk, "scope_overrides.csv"),
                      col_types = cols(.default = col_character()), na = "") |>
  filter(str_starts(source_row_key, "party_decides:"))
stopifnot(all(overrides$scope_decision %in% c("in", "out")),
          all(overrides$source_row_key %in% std$source_row_key))
std <- std |>
  left_join(select(overrides, source_row_key, override = scope_decision),
            by = "source_row_key", relationship = "one-to-one") |>
  mutate(scope_status = coalesce(override, scope_status)) |>
  select(-override)
cat("\n=== Scope overrides applied:", nrow(overrides), "===\n")

cat("\n=== Final scope status ===\n")
print(count(std, scope_status))

# ---- Write ------------------------------------------------------------------
scoped   <- std |> filter(scope_status == "in") |> select(all_of(std_names))
excluded <- std |> filter(scope_status != "in") |>
  select(all_of(std_names), scope_status)

stopifnot(nrow(scoped) + nrow(excluded) == nrow(std))

write_csv(scoped,   scoped_path,   na = "")
write_csv(excluded, excluded_path, na = "")