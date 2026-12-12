# =============================================================================
# scope_source3_dia.R
#
# Purpose: Keep the Source 3 (Democracy in Action) rows whose endorser is in
#          scope for version 1.
#
# Input:  data/04_standardized/source3_dia_standardized.csv
# Output: data/05_scoped/source3_dia_scoped.csv   (in-scope rows)
#         data/05_scoped/source3_dia_excluded.csv (out-of-scope rows, with
#         scope_status)
#
# Rule: endorser_description names the endorser's office.
#   - In: "U.S. Representative", "U.S. Senator", "Governor" (states only;
#     territorial governors are out) and "Delegate to Congress" (non-voting
#     House delegates).
#   - Out: every other statewide office (lieutenant governor, attorney
#     general, secretary of state, treasurer, auditor, ...).
# Both lists are written out in full. The script stops if a description is in
# neither list, so a new value must be classified by hand before the script
# runs.
# =============================================================================

library(readr)
library(dplyr)

source("scripts/functions/paths.R")

in_path       <- file.path(dir_standardized, "source3_dia_standardized.csv")
scoped_path   <- file.path(dir_scoped, "source3_dia_scoped.csv")
excluded_path <- file.path(dir_scoped, "source3_dia_excluded.csv")

dir.create(dir_scoped, showWarnings = FALSE)

# ---- Read -------------------------------------------------------------------
std <- read_csv(in_path, col_types = cols(.default = col_character()), na = "")
stopifnot(nrow(std) == 811, !anyDuplicated(std$source_row_key))
std_names <- names(std)

# ---- Rule -------------------------------------------------------------------
in_scope_descriptions <- c(
  "U.S. Representative", "U.S. Senator", "Governor", "Delegate to Congress"
)

out_of_scope_descriptions <- c(
  "Lieutenant Governor", "Attorney General", "Secretary of State",
  "Treasurer", "State Treasurer", "Auditor", "State Auditor",
  "Agriculture Commissioner", "Chief Financial Officer", "Land Commissioner",
  "Controller", "Superintendent of Public Instruction", "Insurance Commissioner"
)

unclassified <- setdiff(unique(std$endorser_description),
                        c(in_scope_descriptions, out_of_scope_descriptions))
if (length(unclassified) > 0) {
  stop("Descriptions in neither list: ",
       paste(unclassified, collapse = "; "))
}

territories <- c("PR", "GU", "AS", "MP", "VI")

std <- std |>
  mutate(scope_status = case_when(
    endorser_description == "Governor" & endorser_state %in% territories ~ "out",
    endorser_description %in% in_scope_descriptions ~ "in",
    .default = "out"))

cat("\n=== Scope status by description ===\n")
print(count(std, scope_status, endorser_description), n = Inf)

cat("\n=== Scope status ===\n")
print(count(std, scope_status))

# ---- Write ------------------------------------------------------------------
scoped   <- std |> filter(scope_status == "in") |> select(all_of(std_names))
excluded <- std |> filter(scope_status != "in") |>
  select(all_of(std_names), scope_status)

stopifnot(nrow(scoped) + nrow(excluded) == nrow(std))

write_csv(scoped,   scoped_path,   na = "")
write_csv(excluded, excluded_path, na = "")